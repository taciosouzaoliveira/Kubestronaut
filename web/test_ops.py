import unittest
from unittest.mock import patch

import ops


class Commands(unittest.TestCase):
    def test_invalid(self):
        for d in [
            dict(op="destroy"), dict(op="ligar", name="default"),
            dict(op="perfil", name="../default"),
            dict(op="namespace", name="ks-test;true"),
            dict(op="deployment", ns="default", name="ks", image="test $(hostname)"),
            dict(op="scale", ns="kube-system", name="coredns", count="2"),
            dict(op="scale", ns="default", name="ks", count="999"),
            dict(op="delete", ns="default", name="kubernetes", kind="service"),
            dict(op="delete", ns="default", name="default", kind="namespace"),
            dict(op="delete", ns="default", name="foo", kind="secret"),
        ]:
            with self.subTest(d=d), self.assertRaises(ValueError):
                ops.command(d)

    def test_valid(self):
        self.assertEqual(ops.command(dict(op="scale", ns="default", name="ks", count="2")),
                         ops.K + ["-n", "default", "scale", "deployment", "ks", "--replicas=2"])

    @patch("ops.profile", return_value="cks")
    @patch("ops.run", return_value="<domainsnapshot><state>running</state></domainsnapshot>")
    def test_reject_bad_snapshot_before_stop(self, run, profile):
        with self.assertRaises(ValueError):
            ops.switch("cka")
        self.assertEqual(run.call_count, 1)
        self.assertIn("snapshot-dumpxml", run.call_args.args)
