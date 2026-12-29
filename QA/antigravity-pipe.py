"""Isolated synthetic socket test for the Antigravity PreToolUse hook."""
from pathlib import Path
import json, tempfile, subprocess as sp, os, hashlib

root = Path(__file__).resolve().parents[1]
os.chdir(root)

with tempfile.TemporaryDirectory(dir='/private/tmp') as work:
    w = Path(work)
    def isolate(path):
        return Path(path).read_text().replace('r53-once39-', w.name + '-')

    (w / 'Pipe.swift').write_text(isolate('Mac/Pipe.swift'))
    (w / 'main.swift').write_text('''import Foundation
let mode = CommandLine.arguments[1]
let expectedCmd = CommandLine.arguments[2]
let server = try LocalPipe { bytes, client in
    guard let n = ProjectNotice(bytes),
          n.text.project.hasPrefix("Test · "),
          n.text.summary == expectedCmd else { exit(3) }
    if mode == "drop" {
        client.finish()
    } else if mode == "wrong" {
        precondition(client.respond(Data((Request.empty + "A").utf8)))
    } else if mode == "old" {
        precondition(client.respond(Data((n.token + "C").utf8)))
    } else if mode == "deny" {
        precondition(client.respond(Data((n.token + "N").utf8)))
    } else if mode == "allow" {
        precondition(client.respond(Data((n.token + "A").utf8)))
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { exit(0) }
}
print("ready")
fflush(stdout)
DispatchQueue.main.asyncAfter(deadline: .now() + 10) { exit(4) }
dispatchMain()
''')
    cache = os.environ.get('TMPDIR', '/tmp') + '/r53-agy-cache'
    swift = ['swiftc', '-module-cache-path', cache, 'iOS/Sources/Protocol.swift']
    sp.run(swift + [w / 'main.swift', w / 'Pipe.swift', '-o', w / 'R53Doti'], check=True)
    digest = hashlib.sha256((w / 'R53Doti').read_bytes()).hexdigest()
    (w / 'Pin.swift').write_text('let macDigest = "' + digest + '"\n')
    (w / 'main.swift').write_text(isolate('Projects/Antigravity/main.swift'))
    sp.run(swift + ['Projects/Projects.swift', w / 'Pin.swift', w / 'main.swift', '-o', w / 'agy-hook'], check=True)

    project = Path('/tmp') / w.name / 'Test'
    project.mkdir(parents=True, exist_ok=True)

    def make_event(cmd, tool='run_command', event_name='PreToolUse', cwd=None):
        return {
            'hookEventName': event_name,
            'conversationId': 'conv-test-1',
            'cwd': str(cwd or project),
            'stepIdx': 1,
            'toolCall': {
                'id': 'call-1',
                'name': tool,
                'args': {'CommandLine': cmd, 'WaitMsBeforeAsync': 5000}
            }
        }

    def run_hook(ev):
        return sp.check_output([w / 'agy-hook'], input=json.dumps(ev).encode(), timeout=15)

    # 1. No relay running -> empty output (fail-open to normal Antigravity behavior)
    assert run_hook(make_event('/bin/pwd')) == b''
    # 2. Non-matching commands / tools / events / unsafe args -> empty output
    assert run_hook(make_event('/bin/ls -la && pwd')) == b''
    assert run_hook(make_event('/bin/ls -R')) == b''
    assert run_hook(make_event('echo hi')) == b''
    assert run_hook(make_event('/bin/pwd', tool='read_file')) == b''
    assert run_hook(make_event('/bin/pwd', event_name='PostToolUse')) == b''
    def make_event_args(cmd, extra_args):
        ev = make_event(cmd)
        ev['toolCall']['args'].update(extra_args)
        return ev
    assert run_hook(make_event_args('/bin/pwd', {'BypassSandbox': True})) == b''
    assert run_hook(make_event_args('/bin/pwd', {'IsDaemon': True})) == b''
    assert run_hook(make_event_args('/bin/pwd', {'UnknownFlag': 'x'})) == b''
    # Safe explicit false flags remain eligible (unavailable -> empty without relay)
    assert run_hook(make_event_args('/bin/pwd', {'BypassSandbox': False, 'IsDaemon': False})) == b''
    print('unavailable and filter checks OK')

    # 3. Relay responses
    for mode, expected_decision in [
        ('allow', 'allow'),
        ('deny', 'deny'),
        ('drop', 'deny'),
        ('wrong', 'deny'),
        ('old', 'deny'),
    ]:
        cmd = '/usr/bin/sw_vers' if mode in ('allow', 'deny') else '/bin/pwd'
        proc = sp.Popen([w / 'R53Doti', mode, cmd], stdout=sp.PIPE)
        assert proc.stdout.readline().strip() == b'ready'
        out = run_hook(make_event(cmd))
        rc = proc.wait(timeout=15)
        assert rc == 0, f'{mode}: server rc={rc}, hook out={out!r}'
        parsed = json.loads(out)
        assert parsed['decision'] == expected_decision, f'{mode}: got {parsed}'
        print(mode, 'OK ->', parsed['decision'])

    folder = Path('/private/tmp') / (w.name + '-' + str(os.getuid()))
    (folder / 'relay').unlink(missing_ok=True)
    if folder.exists():
        folder.rmdir()
print('ANTIGRAVITY_HOOK_OK')
