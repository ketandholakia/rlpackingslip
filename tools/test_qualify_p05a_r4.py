"""Python safety checks for report validation; these are not Delphi tests."""
import tempfile
from pathlib import Path
import unittest
from qualify_p05a_r4 import validate_report


class ReportGuards(unittest.TestCase):
    def check(self,body,count=1,names=None):
        with tempfile.TemporaryDirectory(prefix='RL_R4_report_') as root:
            path=Path(root)/'result.xml'
            path.write_text(body)
            return validate_report(path,count,names)

    def test_zero_tests_rejected(self):
        with self.assertRaises(RuntimeError):self.check('<test-results/>')

    def test_failed_test_rejected(self):
        with self.assertRaises(RuntimeError):
            self.check('<test-results><test-case name="A" executed="true" success="false"/></test-results>')

    def test_unexecuted_test_rejected(self):
        with self.assertRaises(RuntimeError):
            self.check('<test-results><test-case name="A" executed="false" success="true"/></test-results>')

    def test_wrong_name_rejected(self):
        with self.assertRaises(RuntimeError):
            self.check('<test-results><test-case name="Other" executed="true" success="true"/></test-results>',names=['Expected'])

    def test_suite_error_rejected(self):
        with self.assertRaises(RuntimeError):
            self.check('<test-results errors="1"><test-case name="A" executed="true" success="true"/></test-results>')

    def test_named_pass_accepted(self):
        self.assertEqual(1,self.check('<test-results><test-case name="Fixture.Expected" executed="True" success="True"/></test-results>',names=['Expected']))


if __name__=='__main__':unittest.main()
