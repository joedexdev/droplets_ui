"""Synthetic schema tests; no browser, renderer or runtime parity evidence."""
import copy
import unittest

from transient_phase_audit import local_bracket


class LocalPhaseAuditTest(unittest.TestCase):
    def setUp(self):
        self.view = {"width": 393, "height": 852, "dpr": 2}
        self.frame = {"width": 786, "height": 1704, "metadata": {"timestamp": 1.15},
                      "sha256": "a"*64, "sessionId": 1}
        self.samples = [self.sample(1100), self.sample(1200)]

    def sample(self, epoch):
        t = epoch-1000
        return {"t":t,"epoch":epoch,"url":"http://fixture","scrollY":0,"theme":"light",
                "viewport":{"w":393,"h":852,"dpr":2},"states":{"success":True},
                "observationInterval":{"startT":t-2,"endT":t,"epochStart":epoch-2,"epochEnd":epoch},
                "stageObservation":{"t":t-1,"stage":True,"count":1,"previewActive":True,"theme":"light",
                    "rect":{"x":20,"y":100,"w":200,"h":200},"clip":{"left":0,"top":0,"right":393,"bottom":852},
                    "visibleFraction":1,"controls":[],"text":"fixture",
                    "engineMarkers":{"hosts":1,"ready":1,"canvases":[]}}}

    def audit(self):
        return local_bracket(self.frame,self.samples,"success",self.view)

    def test_local_bracket_is_never_cross_runtime_match(self):
        result=self.audit()
        self.assertTrue(result["localStageBracketVerified"])
        self.assertFalse(result["crossRuntimeMatch"])
        self.assertEqual(result["stageBracket"]["before"]["pixelRect"],[40,200,400,400])

    def test_legacy_dom_does_not_substitute_for_two_stage_reads(self):
        for s in self.samples:
            s["dom"]=s.pop("stageObservation")
        result=self.audit()
        self.assertFalse(result["localStageBracketVerified"])
        self.assertIn("before: no actual per-sample stage observation and read interval",result["gaps"])

    def test_adversarial_geometry_clock_state_and_dpr(self):
        original=copy.deepcopy(self.samples)
        for change,expected in (
                (lambda: self.samples[1]["stageObservation"]["rect"].update(x=21),"stage geometry changed"),
                (lambda: self.samples[1]["stageObservation"]["rect"].update(x=20.1),"fractional physical stage"),
                (lambda: self.samples[1]["stageObservation"]["clip"].update(right=100),"stage is clipped"),
                (lambda: self.samples[1]["states"].update(success=1),"phase state not true"),
                (lambda: self.samples[1]["viewport"].update(dpr=1),"sample viewport/DPR differs"),
                (lambda: self.samples[1]["observationInterval"].update(startT=140,epochStart=1140),
                 "frame timestamp overlaps"),
                (lambda: self.samples[1].update(epoch=1100),"invalid or ambiguous")):
            self.samples=copy.deepcopy(original)
            change()
            result=self.audit()
            self.assertFalse(result["localStageBracketVerified"])
            self.assertTrue(any(expected in g for g in result["gaps"]),result["gaps"])
        self.samples=copy.deepcopy(original)
        self.frame.update(width=393,height=852)
        self.assertIn("compositor dimensions differ from required physical viewport",self.audit()["gaps"])


if __name__=="__main__":
    unittest.main()
