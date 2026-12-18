import unittest
from verify_idtra_edit_runtime import verify


class VerifyIdtraEditRuntimeTests(unittest.TestCase):
    def setUp(self):
        self.calls = []
        self.case_id = '00000000-0000-0000-0000-000000000001'

    def fake(self, url, token=None):
        self.calls.append((url, bool(token)))
        if url.endswith('/version.json'):
            return 200, {'version': '7.13.5', 'channel': 'staging'}
        if url.endswith('/api/health/operations'):
            return 200, {'version': '1.15.3', 'status': 'Ready'}
        if url.endswith('/health'):
            return 200, {'status': 'Healthy'}
        if url.endswith('/edit-context'):
            return 200, {'caseId':self.case_id,'idtra':'IDTRA13091','canEditGeneral':True,'itinerary':{},'stages':[]}
        if url.endswith('/associated-teams'):
            return (200, {'caseId':self.case_id,'teams':[],'canManage':True}) if token else (401, None)
        if url.endswith('/' + self.case_id):
            return 200, {'idtra':'IDTRA13091','version':1}
        if '/cases?' in url:
            return 200, {'items':[{'id':self.case_id,'idtra':'IDTRA13091'}]}
        raise AssertionError('unexpected endpoint')

    def test_full_readonly_checks(self):
        verify('staging', '7.13.5', '1.15.3', token='test-token', get=self.fake)
        self.assertEqual(len(self.calls),8)
        self.assertFalse(self.calls[-1][1])

    def test_missing_auth_fails_closed(self):
        with self.assertRaisesRegex(RuntimeError,'QA authorization'):
            verify('staging', '7.13.5','1.15.3', get=self.fake)
        self.assertEqual(len(self.calls),3)

    def test_old_version_fails_closed(self):
        with self.assertRaisesRegex(RuntimeError,'Web version'):
            verify('staging','7.13.6','1.15.3', get=self.fake)
        self.assertEqual(len(self.calls),1)

    def test_public_only_is_not_authenticated(self):
        verify('staging','7.13.5','1.15.3', public_only=True, get=self.fake)
        self.assertEqual(len(self.calls),3)
        self.assertFalse(any(x[1] for x in self.calls))
