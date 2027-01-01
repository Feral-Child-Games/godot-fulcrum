class_name FcCampaignInfo
extends RefCounted
## What the [code]campaign.json[/code] of a campaign or plug-in says.
##
## Get it with [method FcCampaigns.info] or [method FcCampaigns.scan], which read only that file,
## and pass it to [method FcCampaigns.load]:
## [codeblock]
## var info := FcCampaigns.info("user://mods/tougher_raiders")
## if not info.usable:
## 	print("\n".join(info.findings.errors()))
## [/codeblock]

## Highest [code]format[/code] of a [code]campaign.json[/code] that can be read.
const FORMAT := 1

var folder := ""                    ## Path of its folder, without a slash at the end.
var id := ""                        ## Its id. Plug-ins and saved games refer to it.
var title := ""                     ## Name shown to the player, [code]name[/code] in the file.
var version := ""                   ## Its version, such as [code]1.0.0[/code].
var author := ""                    ## Who made it. Can be empty.
var license := ""                   ## Its license, such as [code]CC0-1.0[/code]. Can be empty.
var about := ""                     ## Description to show to the player. Can be empty.
## If [code]true[/code], it is a plug-in, which changes a campaign.
var is_plugin := false
## Ids of the campaigns that a plug-in works with. Empty for any.
var made_for: Array[String] = []
var requires: Array[String] = []    ## Ids of the plug-ins that must be loaded with it.
var conflicts: Array[String] = []   ## Ids of the plug-ins that cannot be loaded with it.
var after: Array[String] = []       ## Ids of the plug-ins that load before it if they are used.
## The rules it changes, as written in the file. The keys are names of members of [FcCampaignRules].
var rules: Dictionary = {}
## The one with the same id in an earlier folder that this one replaces, or [code]null[/code]. Set
## by [method FcCampaigns.scan].
var hides: FcCampaignInfo
## If [code]false[/code], it cannot be loaded, for example because the folder or the file does not
## exist. [member findings] says why.
var usable := true
var findings := FcCampaignReport.new() ## The problems found in the file.
