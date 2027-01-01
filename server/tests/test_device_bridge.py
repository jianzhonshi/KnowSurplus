import subprocess
import unittest
from server.device_bridge import DeviceBridge


class BridgeTests(unittest.TestCase):
    def test_later_connection_and_reconnect_recreate_only_missing_reverse(self):
        devices, ports, calls = ['[Empty]'], [''], []
        def run(args):
            calls.append(args)
            if args == ['list', 'targets', '-v']: return devices[0]
            if args == ['fport', 'ls']: return ports[0]
            return 'Forwardport result:OK'
        bridge = DeviceBridge('hdc', run)
        bridge.synchronize()
        self.assertEqual(len(calls), 1)
        devices[0] = '127.0.0.1:5555\tTCP\tConnected\tlocalhost\thdc\nCOM3\tUART\tReady\tunknown\thdc'
        bridge.synchronize()
        forward = ['-t', '127.0.0.1:5555', 'rport', 'tcp:8765', 'tcp:8765']
        self.assertEqual(calls.count(forward), 1)
        ports[0] = '127.0.0.1:5555 tcp:8765 tcp:8765 [Reverse]'
        bridge.synchronize()
        self.assertEqual(calls.count(forward), 1)
        ports[0] = '127.0.0.1:5555 tcp:15037 ark:123 [Forward]'
        bridge.synchronize()
        self.assertEqual(calls.count(forward), 2)

    def test_usb_device_supported_and_other_devices_rules_do_not_suppress_forwarding(self):
        calls = []
        def run(args):
            calls.append(args)
            if args[0] == 'list': return 'real-device USB Connected localhost hdc'
            if args[0] == 'fport': return 'different-device tcp:8765 tcp:8765 [Reverse]'
            return 'OK'
        DeviceBridge('hdc', run).synchronize()
        self.assertIn(['-t', 'real-device', 'rport', 'tcp:8765', 'tcp:8765'], calls)

    def test_watcher_stops_cleanly_after_hdc_timeout(self):
        def run(args): raise subprocess.TimeoutExpired('hdc', 5)
        bridge = DeviceBridge('hdc', run)
        bridge.start()
        bridge.stop()
        self.assertFalse(bridge.thread.is_alive())
