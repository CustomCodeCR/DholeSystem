import unittest
from validate_reports_mapping import CAPABILITIES, validate
class MappingTests(unittest.TestCase):
    def setUp(self):
        self.runtime = {"Reports__InternalKeys__"+cap: str(i)*64 for i,cap in enumerate(CAPABILITIES)}
        client = {k.replace("Reports__InternalKeys__", "Reports__Client__InternalKeys__"):v for k,v in self.runtime.items()}
        self.services = {"reports-api":{"environment":dict(self.runtime)}, "pricing-api":{"environment":dict(client)}, "pricing-workers":{"environment":dict(client)}}
    def test_match(self): validate(self.services,self.runtime)
    def test_missing(self):
        self.services["pricing-workers"]["environment"].pop("Reports__Client__InternalKeys__Template")
        with self.assertRaises(ValueError): validate(self.services,self.runtime)
    def test_active_mismatch(self):
        self.runtime["Reports__InternalKeys__Template"]="x"*64
        with self.assertRaises(ValueError): validate(self.services,self.runtime)
    def test_reused(self):
        self.services["reports-api"]["environment"]["Reports__InternalKeys__Template"]=self.runtime["Reports__InternalKeys__QuoteGroup"]
        with self.assertRaises(ValueError): validate(self.services,self.runtime)
if __name__=="__main__": unittest.main()
