"""Keep the local demo service reachable after devices connect or restart."""
import subprocess
import threading


class DeviceBridge:
    def __init__(self, hdc_path, runner=None):
        self.hdc_path = hdc_path
        self.runner = runner or self._run
        self.stopped = threading.Event()
        self.thread = None

    def _run(self, arguments):
        result = subprocess.run([self.hdc_path, *arguments], capture_output=True, text=True,
                                encoding='utf-8', errors='replace', timeout=5,
                                creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
        return result.stdout if result.returncode == 0 else ''

    def synchronize(self):
        devices = []
        for line in self.runner(['list', 'targets', '-v']).splitlines():
            fields = line.split()
            # Ignore unconnected UART entries and diagnostic output.
            if len(fields) >= 3 and fields[1] in ('TCP', 'USB') and fields[2] == 'Connected':
                devices.append(fields[0])
        if not devices:
            return
        ports = self.runner(['fport', 'ls']).splitlines()
        for device in devices:
            present = any(line.split() == [device, 'tcp:8765', 'tcp:8765', '[Reverse]'] for line in ports)
            if not present:
                self.runner(['-t', device, 'rport', 'tcp:8765', 'tcp:8765'])

    def start(self):
        if self.thread is not None:
            return
        def watch():
            while not self.stopped.is_set():
                try:
                    self.synchronize()
                except (OSError, subprocess.SubprocessError):
                    pass  # HDC can restart while the IDE or device reconnects.
                self.stopped.wait(3)
        self.thread = threading.Thread(target=watch, name='device-bridge', daemon=True)
        self.thread.start()

    def stop(self):
        self.stopped.set()
        if self.thread is not None:
            self.thread.join(timeout=1)
