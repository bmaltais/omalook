# pty-answer.py ANSWER COMMAND...: runs COMMAND with a terminal as its stdin and stdout, types ANSWER and Enter when the
# prompt "[y/N] " appears, prints what the command printed, and exits with its status.
import os, pty, select, signal, sys

answer, *cmd = sys.argv[1:]
pid, fd = pty.fork()
if pid == 0:
    os.execvp(cmd[0], cmd)
out, sent = b"", False
while True:
    ready, _, _ = select.select([fd], [], [], 60)
    if not ready:
        os.kill(pid, signal.SIGKILL)
        print("pty-answer: timed out", file=sys.stderr)
        sys.exit(99)
    try:
        data = os.read(fd, 4096)
    except OSError:
        break
    if not data:
        break
    out += data
    if not sent and out.endswith(b"[y/N] "):
        os.write(fd, (answer + "\n").encode())
        sent = True
_, status = os.waitpid(pid, 0)
sys.stdout.buffer.write(out.replace(b"\r\n", b"\n"))
sys.exit(os.waitstatus_to_exitcode(status))
