"""Encrypted Restic collection and official Proton Drive transport for prepotente.

Collection/control commands run as root. Upload runs as proton-backup and
can read the encrypted repository, but not its password or application state.
"""
import contextlib
import codecs
from collections import deque
import datetime as dt
import errno
import fcntl
import grp
import hashlib
import json
import os
from pathlib import Path
import pwd
import pty
import re
import select
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
import uuid


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def run(*args, quiet=True, **kwargs):
    result = subprocess.run(list(map(str, args)), capture_output=quiet, **kwargs)
    if result.returncode:
        # Tool stderr can contain account/session information. Keep it private.
        error = ((result.stdout or b'') + (result.stderr or b'')) if quiet else b''
        if error:
            (LOG / 'last-command-error.txt').write_bytes(error)
        where = 'private last-command-error.txt' if error else 'the service journal'
        raise RuntimeError(f'{Path(str(args[0])).name} failed (exit {result.returncode}); see {where}.')
    return result


def atomic(path, value, mode=0o600):
    tmp = path.with_name(path.name + '.new')
    with tmp.open('w') as handle:
        json.dump(value, handle, indent=2)
        handle.write('\n')
    tmp.chmod(mode)
    tmp.replace(path)


def now():
    return dt.datetime.now(dt.timezone.utc).isoformat()


def verification_completed():
    # Accept the previous verified schedule markers during the manual-only
    # transition, without making the user sign in or repeat verification.
    return any((ROOT / name).is_file() for name in ('verified', 'enabled', 'paused'))


def restic(repo, *args, progress=False, **kwargs):
    command = ['restic', '--repo', repo, '--password-file', C['passwordFile'],
               '--cache-dir', ROOT / 'restic-cache', '--compression', 'auto', *args]
    if progress:
        return restic_progress(command, **kwargs)
    return run(*command, **kwargs)


_progress_times = {}
_ansi = re.compile(r'\x1b\[[0-?]*[ -/]*[@-~]')


def report_progress(phase, values, force=False, reset=False):
    """Publish only numeric counters/state, never tool output or source filenames."""
    timestamp = time.monotonic()
    if not force and timestamp - _progress_times.get(phase, -1e9) < 10:
        return
    path = (ROOT if phase == 'collection' else PUBLISHER) / (phase + '-progress.json')
    try:
        previous = json.loads(path.read_text()) if path.exists() and not reset else {}
    except json.JSONDecodeError:
        previous = {}
    if not isinstance(previous, dict):
        previous = {}
    record = {**previous, **values, 'updated': now()}
    if reset:
        record['started'] = record['updated']
    _progress_times[phase] = timestamp
    if phase == 'upload' and record.get('objects_total'):
        done = record.get('uploaded', 0) + record.get('skipped', 0) + record.get('failed', 0)
        record['percent_objects'] = min(100, done / record['objects_total'] * 100)
    state = record.get('state', 'running')
    if phase == 'collection' and state == 'backing-up':
        text = (f"Local backup: {record.get('percent', 0):.1f}% bytes; "
                f"{record.get('bytes_done', 0)/1e9:.2f}/{record.get('bytes_total', 0)/1e9:.2f} GB; "
                f"{record.get('files_done', 0)}/{record.get('files_total', 0)} files")
        if record.get('seconds_remaining', 0) > 0:
            text += f"; estimated {record['seconds_remaining']/60:.0f} min remaining"
    elif phase == 'upload' and state == 'uploading':
        done = record.get('uploaded', 0) + record.get('skipped', 0) + record.get('failed', 0)
        total = record.get('objects_total', 0)
        percent = min(100, done / total * 100) if total else 0
        record['percent_objects'] = percent
        text = (f"Proton upload: {percent:.1f}% objects ({done}/{total}); "
                f"uploaded {record.get('uploaded', 0)}, skipped {record.get('skipped', 0)}, "
                f"failed {record.get('failed', 0)}, queued {record.get('queued', 0)}")
        active = record.get('active_percent', [])
        if active:
            text += '; active files ' + ', '.join(f'{value:.0f}%' for value in active)
    else:
        text = f'{phase.capitalize()}: {state}'
        if state == 'verifying':
            text += f" ({record.get('verified_samples', 0)}/3 encrypted samples checked)"
    print(text, flush=True)
    # Include derived counters in the persisted view too.
    atomic(path, record)


def stream_process(command, on_line, heartbeat, *, terminal=False, env=None, cwd=None):
    """Stream bounded output; a PTY activates Proton's otherwise-hidden progress.

    Raw output, including the per-item failure summary, stays in private files.
    Only on_line's allowlisted counters reach the public journal.
    """
    tail = deque(maxlen=512)
    master = slave = None
    process = None
    with tempfile.TemporaryFile() as errors:
        try:
            if terminal:
                master, slave = pty.openpty()
            process = subprocess.Popen(list(map(str, command)), stdin=subprocess.DEVNULL,
                stdout=slave if terminal else subprocess.PIPE, stderr=errors, env=env, cwd=cwd)
            if slave is not None:
                os.close(slave)
                slave = None
            descriptor = master if terminal else process.stdout.fileno()
            decoder = codecs.getincrementaldecoder('utf-8')(errors='replace')
            pending = ''
            while True:
                readable, _, _ = select.select([descriptor], [], [], 1)
                heartbeat()
                if not readable:
                    continue
                try:
                    chunk = os.read(descriptor, 65536)
                except OSError as error:
                    if terminal and error.errno == errno.EIO:
                        chunk = b''
                    else:
                        raise
                pending += decoder.decode(chunk, final=not chunk).replace('\r', '\n')
                lines = pending.split('\n')
                pending = lines.pop()
                for line in lines:
                    line = _ansi.sub('', line).strip()
                    if line:
                        tail.append(line)
                        on_line(line)
                if not chunk:
                    if pending.strip():
                        line = _ansi.sub('', pending).strip()
                        tail.append(line)
                        on_line(line)
                    break
                require(len(pending) <= 1024 * 1024, 'Tool emitted an oversized progress line.')
            returncode = process.wait()
            errors.seek(0, os.SEEK_END)
            length = errors.tell()
            errors.seek(max(0, length - 65536))
            private_output = ('\n'.join(tail) + '\n').encode() + errors.read()
            (LOG / 'last-transfer-output.txt').write_bytes(private_output)
            if returncode:
                (LOG / 'last-command-error.txt').write_bytes(private_output)
                raise RuntimeError(f'{Path(str(command[0])).name} failed (exit {returncode}); full item errors saved privately in last-command-error.txt.')
        finally:
            if process is not None and process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()
            for descriptor in (master, slave):
                if descriptor is not None:
                    os.close(descriptor)
            if process is not None and process.stdout is not None:
                process.stdout.close()


def restic_progress(command, **kwargs):
    status = {'state': 'backing-up'}
    summary = None
    def on_line(line):
        nonlocal summary
        try:
            message = json.loads(line)
        except json.JSONDecodeError:
            return
        if message.get('message_type') == 'summary':
            summary = message
        elif message.get('message_type') == 'status':
            fields = {'bytes_done': 'bytes_done', 'total_bytes': 'bytes_total',
                      'files_done': 'files_done', 'total_files': 'files_total',
                      'seconds_remaining': 'seconds_remaining'}
            for source, target in fields.items():
                if isinstance(message.get(source), (int, float)):
                    status[target] = max(0, message[source])
            status['percent'] = min(100, max(0, float(message.get('percent_done', 0)) * 100))
    report_progress('collection', status, force=True)
    try:
        stream_process(command, on_line, lambda: report_progress('collection', status),
                       env={**os.environ, 'RESTIC_PROGRESS_FPS': '1'}, **kwargs)
    except Exception:
        report_progress('collection', {**status, 'state': 'failed'}, force=True)
        raise
    require(summary is not None, 'Restic finished without a completed snapshot summary.')
    report_progress('collection', {'state': 'checking', 'percent': 100,
                    'bytes_done': summary.get('total_bytes_processed', 0),
                    'bytes_total': summary.get('total_bytes_processed', 0),
                    'files_done': summary.get('total_files_processed', 0),
                    'files_total': summary.get('total_files_processed', 0)}, force=True)
    return subprocess.CompletedProcess(command, 0, stdout=json.dumps(summary).encode())


def parse_proton_progress(line, status):
    match = re.search(r'Uploaded (\d+)(?: \| Failed (\d+))?(?: \| Skipped (\d+))? \| Queued (\d+)', line)
    if match:
        status.update(zip(('uploaded', 'failed', 'skipped', 'queued'), (int(value or 0) for value in match.groups())))
        status['active_percent'] = []
    else:
        active = re.search(r'(\d+(?:\.\d+)?)%\s+\S+\s+\(', line)
        footer = re.fullmatch(r'(Uploaded|Skipped|Failed): (\d+) items(?: \(.*\))?', line)
        if active:
            status.setdefault('active_percent', []).append(min(100, float(active[1])))
            status['active_percent'] = status['active_percent'][-8:]
        elif footer:
            status[footer[1].lower()] = int(footer[2])


def proton_upload_progress(command, repo):
    paths = [repo / name for name in ('config', 'keys', 'data', 'index', 'snapshots')]
    entries = [entry for path in paths for entry in ([path] + list(path.rglob('*')) if path.is_dir() else [path])]
    status = {'state': 'uploading', 'objects_total': len(entries),
              'repository_bytes': sum(path.stat().st_size for path in entries if path.is_file()),
              'uploaded': 0, 'skipped': 0, 'failed': 0, 'queued': len(entries)}
    print(f"Encrypted repository: {status['repository_bytes']/1e9:.2f} GB; checking/uploading {len(entries)} objects. Matching objects will be skipped.", flush=True)
    report_progress('upload', status, force=True, reset=True)
    try:
        stream_process(command, lambda line: parse_proton_progress(line, status),
                       lambda: report_progress('upload', status), terminal=True,
                       env={**os.environ, **publisher_env()})
    except Exception:
        report_progress('upload', {**status, 'state': 'failed'}, force=True)
        raise
    status.update(state='uploaded', queued=0, active_percent=[])
    report_progress('upload', status, force=True)


def share_encrypted(repo):
    group = grp.getgrnam(C['publisher']).gr_gid
    for base, dirs, files in os.walk(repo):
        for path in [Path(base)] + [Path(base) / name for name in files]:
            require(not path.is_symlink(), 'Unexpected symlink inside encrypted repository.')
            os.chown(path, 0, group)
            path.chmod(0o750 if path.is_dir() else 0o640)
        require(all(not (Path(base) / name).is_symlink() for name in dirs), 'Unexpected repository link.')


@contextlib.contextmanager
def repository_lock(shared=False):
    with (ROOT / 'repository.lock').open('rb' if shared else 'ab') as handle:
        fcntl.flock(handle, fcntl.LOCK_SH if shared else fcntl.LOCK_EX)
        yield


def unit(name):
    return name if name.endswith(('.service', '.timer')) else name + '.service'


def resume():
    receipt = ROOT / 'paused-units.json'
    if not receipt.exists():
        return
    active = json.loads(receipt.read_text())
    known = {unit(name) for name in C['homeUnits'] + C['appUnits']}
    require(isinstance(active, list) and set(active) <= known, 'Invalid paused-unit receipt; inspect manually.')
    if active:
        run('systemctl', 'start', *active)
    receipt.unlink()


@contextlib.contextmanager
def paused(names):
    resume()  # Recover a previous interrupted collection before doing anything else.
    names = [unit(name) for name in names]
    active = [name for name in names if subprocess.run(['systemctl', 'is-active', '--quiet', name]).returncode == 0]
    atomic(ROOT / 'paused-units.json', active)
    try:
        run('systemctl', 'stop', *names)
        for name in names:
            pid = run('systemctl', 'show', name, '-p', 'MainPID', '--value').stdout.strip()
            require(pid in (b'', b'0'), 'An application did not stop; backup cancelled.')
        yield
    finally:
        resume()


def copy_paths(staging, paths):
    for name in paths:
        require((Path('/') / name).is_dir(), f'Expected application state directory missing: {name}')
        destination = staging / 'state' / name
        destination.mkdir(parents=True)
        run('rsync', '-aHAX', '--numeric-ids', '--no-devices', '--no-specials',
            str(Path('/') / name) + '/', str(destination) + '/')


def dump(staging, database):
    with (staging / 'databases' / (database + '.dump')).open('wb') as handle:
        run('runuser', '-u', 'postgres', '--', 'env', 'PATH=' + os.environ['PATH'], 'pg_dump', '--format=custom', '--compress=0', database,
            stdout=handle, quiet=False)


def collect():
    run(C['storageCheck'])
    require(Path(C['passwordFile']).is_file(), 'Backup password is not installed.')
    require(shutil.disk_usage(ROOT).free > 30 * 1024**3, 'Less than 30 GiB free on system SSD; backup cancelled.')
    staging = ROOT / 'staging'
    require(not os.path.ismount(staging / 'media'), 'A previous backup mount is still present.')
    if staging.exists():
        shutil.rmtree(staging)
    staging.mkdir(mode=0o700)
    (staging / 'databases').mkdir()
    (staging / 'media').mkdir()
    snapshot = C['dataset'] + '@prepotente-backup-' + uuid.uuid4().hex
    photo_snapshot = C.get('photoDataset', '') + '@' + snapshot.split('@')[1] if C.get('photoDataset') else None
    if photo_snapshot:
        (staging / 'photos').mkdir()
    made_snapshot = mounted = False
    photos_mounted = False
    try:
        report_progress('collection', {'state': 'staging-home'}, force=True, reset=True)
        print('Briefly pausing home controllers to copy matched state and HA database...', flush=True)
        with paused(C['homeUnits']):
            copy_paths(staging, C['homePaths'])
            dump(staging, 'hass')
        print('Home controllers resumed. Collecting remaining application state...', flush=True)
        report_progress('collection', {'state': 'staging-apps'}, force=True)
        with paused(C['appUnits']):
            copy_paths(staging, C['appPaths'])
            dump(staging, 'nextcloud')
            if photo_snapshot:
                dump(staging, 'immich')
            with (staging / 'databases' / 'globals.sql').open('wb') as handle:
                run('runuser', '-u', 'postgres', '--', 'env', 'PATH=' + os.environ['PATH'], 'pg_dumpall', '--globals-only', stdout=handle, quiet=False)
            home = staging / 'home' / 'petter'
            home.mkdir(parents=True)
            run('rsync', '-aHAX', '--numeric-ids', '--no-devices', '--no-specials',
                '--exclude=/Media', '--exclude=/Downloads', '--exclude=/.cache',
                '--exclude=/.local/share/Trash', '--exclude=/migration-backups',
                '--exclude=/migration-repo-backups', '/home/petter/', str(home) + '/')
            system = staging / 'system' / 'ssh'
            system.mkdir(parents=True)
            run('rsync', '-aHAX', '--no-devices', '--no-specials', '/etc/ssh/', str(system) + '/')
            readiness = staging / 'system' / 'readiness'
            readiness.mkdir()
            for name in C['readinessPaths']:
                path = Path(name)
                require(path.is_file() and not path.is_symlink(), 'Expected production readiness marker missing.')
                shutil.copy2(path, readiness / path.name)
            run('zfs', 'snapshot', snapshot, *([photo_snapshot] if photo_snapshot else []))
            made_snapshot = True
        print('Applications resumed. Reading selected books and photos from read-only ZFS snapshots.', flush=True)
        snapshot_path = Path(C['mediaRoot']) / '.zfs' / 'snapshot' / snapshot.split('@')[1]
        run('mount', '--bind', snapshot_path, staging / 'media')
        mounted = True
        if photo_snapshot:
            photo_path = Path(C['photoRoot']) / '.zfs' / 'snapshot' / photo_snapshot.split('@')[1]
            run('mount', '--bind', photo_path, staging / 'photos')
            photos_mounted = True
        media = ['media/' + name for name in C['libraries'] if (staging / 'media' / name).is_dir()]
        require('media/Audiobooks' in media and 'media/Books' in media, 'Required library missing from backup snapshot.')
        if not (REPO / 'config').exists():
            require(not REPO.exists() or not any(REPO.iterdir()), 'Refusing to initialize a nonempty backup repository.')
            restic(REPO, 'init')
        result = restic(REPO, 'backup', '--json', '--host', 'prepotente', '--tag', 'production',
                        '--one-file-system', 'state', 'databases', 'home', 'system', *media,
                        *(['photos'] if photo_snapshot else []), cwd=staging, progress=True)
        summaries = [json.loads(line) for line in result.stdout.splitlines() if line.strip()]
        summary = next(item for item in reversed(summaries) if item.get('message_type') == 'summary')
        require(summary.get('snapshot_id'), 'Restic did not report a completed snapshot.')
        restic(REPO, 'forget', '--host', 'prepotente', '--tag', 'production', '--group-by', 'host,tags',
               '--keep-daily', '14', '--keep-weekly', '8', '--keep-monthly', '12', '--prune')
        restic(REPO, 'check')
        config = json.loads(restic(REPO, 'cat', 'config').stdout)
        require(re.fullmatch('[0-9a-f]{64}', config['id']), 'Unexpected Restic repository identity.')
        atomic(ROOT / 'repository-id.json', config['id'], 0o640)
        os.chown(ROOT / 'repository-id.json', 0, grp.getgrnam(C['publisher']).gr_gid)
        atomic(ROOT / 'collection.json', {'completed': now(), 'snapshot': summary['snapshot_id'],
                                         'source_bytes': summary.get('total_bytes_processed')})
        share_encrypted(REPO)
        (ROOT / 'failure.json').unlink(missing_ok=True)
        report_progress('collection', {'state': 'complete', 'percent': 100}, force=True)
        print('Encrypted incremental collection complete; Proton upload is next.', flush=True)
    finally:
        if photos_mounted:
            run('umount', staging / 'photos')
        if mounted:
            run('umount', staging / 'media')
        if made_snapshot:
            for name in [snapshot] + ([photo_snapshot] if photo_snapshot else []):
                run('zfs', 'destroy', name)
        if staging.exists() and not os.path.ismount(staging / 'media'):
            shutil.rmtree(staging)


def publisher_env():
    return {
        'PATH': os.environ['PATH'],  # Keep the pinned tools even if runuser resets PATH.
        'GNUPGHOME': str(PUBLISHER / 'gnupg'),
        'PASSWORD_STORE_DIR': str(PUBLISHER / 'password-store'),
        'PROTON_DRIVE_CACHE_DIR': str(PUBLISHER / 'cli'),
        'PROTON_DRIVE_CREDENTIALS_STORE': 'pass',
        'PROTON_DRIVE_LOG_LEVEL': 'WARNING',
        'XDG_RUNTIME_DIR': str(PUBLISHER / 'runtime'),
    }


def as_publisher(*args, **kwargs):
    env = [name + '=' + value for name, value in publisher_env().items()]
    return run('runuser', '-u', C['publisher'], '--', 'env', *env, *args, **kwargs)


def proton(*args, as_user=False):
    if as_user:
        return as_publisher('proton-drive', *args)
    return run('proton-drive', *args, env={**os.environ, **publisher_env()})


def remote_folder(path, as_user=False):
    # Attempting creation after a failed lookup is harmless and fails closed if
    # the original error was authentication/network related, rather than absence.
    for part in ('/my-files/prepotente-backups', path):
        args = ['proton-drive', 'filesystem', 'info', part, '--json']
        if as_user:
            result = subprocess.run(['runuser', '-u', C['publisher'], '--', 'env',
                *[key + '=' + value for key, value in publisher_env().items()], *args], capture_output=True)
        else:
            result = subprocess.run(args, capture_output=True, env={**os.environ, **publisher_env()})
        if result.returncode:
            parent, name = part.rsplit('/', 1)
            proton('filesystem', 'create-folder', parent, name, as_user=as_user)


def send_repository(repo, remote, as_user=False):
    remote_folder(remote, as_user)
    parts = [repo / name for name in ('config', 'keys', 'data', 'index', 'snapshots')]
    arguments = ['filesystem', 'upload', '--file-conflict-strategy', 'create-new-revision',
                 '--folder-conflict-strategy', 'merge', '--skip-thumbnails', *parts, remote]
    if as_user:
        proton(*arguments, as_user=True)
    else:
        proton_upload_progress(['proton-drive', *arguments], repo)


def digest(path):
    with path.open('rb') as handle:
        return hashlib.file_digest(handle, 'sha256').hexdigest()


def upload():
    require(pwd.getpwuid(os.geteuid()).pw_name == C['publisher'], 'Upload must run as the isolated publisher service.')
    Path(publisher_env()['XDG_RUNTIME_DIR']).mkdir(mode=0o700, exist_ok=True)
    report_progress('upload', {'state': 'connecting'}, force=True, reset=True)
    with repository_lock(shared=True):
        identity = json.loads((ROOT / 'repository-id.json').read_text())
        require(re.fullmatch('[0-9a-f]{64}', identity), 'Invalid repository identity.')
        remote = '/my-files/prepotente-backups/repository-' + identity
        send_repository(REPO, remote)
        report_progress('upload', {'state': 'verifying', 'verified_samples': 0}, force=True)
        # Read back encrypted content, rather than treating an upload exit code
        # alone as proof that this repository is retrievable.
        samples = [REPO / 'config', max((REPO / 'snapshots').iterdir(), key=lambda p: p.stat().st_mtime_ns),
                   max((REPO / 'data').glob('*/*'), key=lambda p: p.stat().st_mtime_ns)]
        with tempfile.TemporaryDirectory(dir=PUBLISHER) as tmp:
            for index, sample in enumerate(samples):
                target = Path(tmp) / str(index)
                target.mkdir()
                relative = sample.relative_to(REPO).as_posix()
                proton('filesystem', 'download', '--file-conflict-strategy', 'remove',
                       '--folder-conflict-strategy', 'merge', remote + '/' + relative, target)
                require(digest(target / sample.name) == digest(sample), 'Cloud sample read-back checksum mismatch.')
                report_progress('upload', {'state': 'verifying', 'verified_samples': index + 1}, force=True)
        atomic(PUBLISHER / 'upload.json', {'completed': now(), 'remote': remote,
                                          'verified': 'config, latest snapshot, one encrypted data pack'})
        (PUBLISHER / 'failure.json').unlink(missing_ok=True)
        report_progress('upload', {'state': 'complete'}, force=True)
        print('Proton upload complete; encrypted samples downloaded and verified.', flush=True)


def setup():
    directories = [publisher_env()[key] for key in ('GNUPGHOME', 'PASSWORD_STORE_DIR', 'XDG_RUNTIME_DIR')]
    as_publisher('mkdir', '-p', *directories)
    as_publisher('chmod', '700', *directories)
    keys = as_publisher('gpg', '--batch', '--with-colons', '--list-secret-keys').stdout.decode()
    if not any(line.startswith('fpr:') for line in keys.splitlines()):
        as_publisher('gpg', '--batch', '--pinentry-mode', 'loopback', '--passphrase', '',
                     '--quick-generate-key', 'Prepotente Proton session', 'default', 'default', 'never')
        keys = as_publisher('gpg', '--batch', '--with-colons', '--list-secret-keys').stdout.decode()
    fingerprint = next(line.split(':')[9] for line in keys.splitlines() if line.startswith('fpr:'))
    as_publisher('pass', 'init', fingerprint)
    print('Sign in through the URL below in your own browser. Keep this terminal open.', flush=True)
    as_publisher('proton-drive', 'auth', 'login', quiet=False)
    print('Login saved in the isolated GPG-encrypted password store. Next: sudo prepotente-backup verify', flush=True)


def verify():
    """Small real cloud round trip, including decrypting a restored Restic file."""
    probe = ROOT / 'verification'
    require(not probe.exists(), 'Previous verification directory exists; inspect it first.')
    probe.mkdir(mode=0o750)
    os.chown(probe, 0, grp.getgrnam(C['publisher']).gr_gid)
    probe.chmod(0o750)  # The root process's 0077 umask would otherwise hide it.
    remote = '/my-files/prepotente-backups/probe-' + uuid.uuid4().hex
    source = probe / 'canary'
    source.write_bytes(os.urandom(64))
    encrypted = probe / 'repository'
    download = PUBLISHER / ('verification-' + uuid.uuid4().hex)
    try:
        restic(encrypted, 'init')
        restic(encrypted, 'backup', '--host', 'prepotente', '--tag', 'verification', source)
        share_encrypted(encrypted)
        send_repository(encrypted, remote, as_user=True)
        as_publisher('mkdir', '-m', '700', download)
        proton('filesystem', 'download', '--file-conflict-strategy', 'remove',
               '--folder-conflict-strategy', 'merge', remote, download, as_user=True)
        restored = download / remote.rsplit('/', 1)[1]
        actual = restic(restored, '--no-lock', 'dump', 'latest', source).stdout
        require(actual == source.read_bytes(), 'Downloaded backup failed the decrypt/restore check.')
        # Only this freshly-created disposable probe is trashed. Production
        # backups are additive and are never deleted from the cloud by this job.
        proton('filesystem', 'trash', remote, as_user=True)
        (ROOT / 'verified').write_text(now() + '\n')
        (ROOT / 'failure.json').unlink(missing_ok=True)
        print('Encrypted cloud restore check passed. Start a manual backup with sudo prepotente-backup run.', flush=True)
    finally:
        shutil.rmtree(download, ignore_errors=True)
        shutil.rmtree(probe)


def main():
    require(socket.gethostname() == 'prepotente', 'Run this command on prepotente.')
    usage = 'Usage: sudo prepotente-backup setup|verify|run|retry-upload|status'
    require(len(sys.argv) in (2, 3), usage)
    command = sys.argv[2] if len(sys.argv) == 3 else 'status'
    if command == 'upload':
        upload()
        return
    require(os.geteuid() == 0, 'Run with sudo on prepotente.')
    if command == 'collect':
        require(verification_completed(), 'Complete setup and the cloud restore check first.')
        with repository_lock():
            collect()
    elif command == 'resume':
        resume()
    elif command == 'setup':
        setup()
    elif command == 'verify':
        with repository_lock():
            verify()
    elif command == 'run':
        require(verification_completed(), 'Complete setup and verify first.')
        run('systemctl', 'start', '--no-block', 'prepotente-backup.service')
        print('Manual backup started. Follow: sudo journalctl -fu prepotente-backup -u prepotente-proton-upload')
    elif command == 'retry-upload':
        require((ROOT / 'collection.json').is_file() and (ROOT / 'repository-id.json').is_file()
                and (REPO / 'config').is_file(), 'No completed local backup to upload.')
        run('systemctl', 'start', '--no-block', 'prepotente-proton-upload.service')
        print('Upload-only retry started. Existing matching files will be skipped; applications are not paused.')
        print('Automatic scheduling is not configured (manual backups only).')
        print('Follow: sudo journalctl -fu prepotente-proton-upload')
    elif command in ('pause', 'enable-schedule'):
        raise RuntimeError('This host uses manual backups only; there is no automatic schedule. Use run or retry-upload.')
    elif command == 'status':
        print('Mode: manual backups only (no timer or boot activation).')
        print('Restore check previously completed:', verification_completed())
        for path in (ROOT / 'collection-progress.json', PUBLISHER / 'upload-progress.json', ROOT / 'collection.json', PUBLISHER / 'upload.json', ROOT / 'failure.json', PUBLISHER / 'failure.json'):
            print(path.name + ':', path.read_text().strip() if path.exists() else 'No successful run recorded')
    else:
        raise RuntimeError(usage)


if __name__ == '__main__':
    os.umask(0o077)
    C = json.loads(Path(sys.argv[1]).read_text())
    ROOT = Path(C['backupRoot'])
    REPO = ROOT / 'repository'
    PUBLISHER = Path(C['publisherState'])
    LOG = ROOT if os.geteuid() == 0 else PUBLISHER
    def interrupted(signum, frame):
        raise RuntimeError('Backup operation interrupted.')
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGINT, interrupted)
    try:
        main()
    except Exception as error:
        try:
            atomic(LOG / 'failure.json', {'failed': now(), 'error': str(error) if isinstance(error, RuntimeError) else type(error).__name__})
            if len(sys.argv) > 2 and sys.argv[2] in ('collect', 'upload'):
                report_progress('collection' if sys.argv[2] == 'collect' else 'upload', {'state': 'failed'}, force=True)
        except OSError:
            pass  # An unauthorized caller cannot write the protected service state.
        print('Backup failed:', str(error) if isinstance(error, RuntimeError) else type(error).__name__, file=sys.stderr)
        sys.exit(1)
