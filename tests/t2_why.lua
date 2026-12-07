-- Aurelia Gathering: the guide line report (/agwhy), with and without a position.
local ns = W.ns
local out = ns.FeetWhy()
W.ok(type(out) == "table" and #out >= 5, "the guide line report has lines")
W.ok(AureliaGatherCopyBox and AureliaGatherCopyBox:IsShown(), "the guide line report opens")
AureliaGatherCopyBox:Hide()
W.slash("/agwhy")
W.ok(AureliaGatherCopyBox:IsShown(), "/agwhy opens it")
AureliaGatherCopyBox:Hide()
ns.SoftTargeting()
W.ok(true, "soft targeting settings never fail")
