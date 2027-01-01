class_name FcLoadedCampaign
extends FcCampaignDb
## A campaign with its plug-ins applied, as [method FcCampaigns.load] returns it. Its entries are
## described in [FcCampaignDb].

var info: FcCampaignInfo            ## The campaign it was loaded from.
var plugins: Array[FcCampaignInfo] = [] ## The plug-ins, in the order they were applied.
## All problems found. [member FcCampaignDb.problems] holds the errors as text.
var findings := FcCampaignReport.new()
## Messages about entries that several plug-ins replace, and which one wins.
var clashes: Array[String] = []
## If [code]false[/code], the validator reports that the campaign cannot be played yet. For the
## checks of your game to set; see [member FcRecordKind.checks].
var can_begin := true
## Changes when a file is added, removed or saved. See [method FcCampaigns.is_stale].
var stamp := 0
