# NextConnectAPI 1.0

The framework exports `_G.NextConnectAPI` once. A plugin should declare required dependencies on both `NextConnect` and `QuestTargets`. Only register metadata during file load. Treat published objects as read-only. The APIs use Lua dot calls.

## Startup

`GetAPIVersion()` returns two numbers. `GetEngineStatus()` begins at `WAITING_CORE`. `GetCapabilities()` initially offers only `engineRegistration`. Core supplies a compatible v1 API to `RegisterEngine(descriptor)`. Only one engine is accepted per session. A rejected handshake reports `INCOMPATIBLE`. After `READY` the framework advertises `targetSource`, `settingsContribution` and `diagnostics`. Only a Core with a private overlay service enables `trackerOverlay`. No host adapter runs until login, saved data initialization and compatibility checks.

## Welcome window

Only the paired Core receives `GetIntegrationInventory()` and detailed `GetPluginStatus(id)` via the optional `acceptReaders` callback during the first compatible engine handshake. These readers include installed hosts and, for diagnostics, their versions. They are separate from the public API. It returns a fresh array of `{title, status}` records for installed supported addons. It returns nil before startup, in combat or if the engine is unavailable. Each host appears once, including aliases. The list includes disabled hosts when WoW can confirm installation. Muting a chat hint leaves the host in this list. Missing plugins appear first, with titles sorted within each group.

| Status | Meaning |
| --- | --- |
| `missing` | WoW confirms the optional plugin is absent on a supported client. |
| `active` | Connect reports the integration as active. |
| `disabled` | The plugin is disabled in Connect or in WoW for this character. |
| `installed` | The plugin is present. Activation has not been confirmed. |
| `builtin` | The addon works directly with Next! and needs no plugin. |
| `unavailable` | There is no matching optional package for the current client. |
| `unknown` | The client's metadata could not establish whether the plugin is installed. |

Core renders the exact package title `NEXT! for <title>` except for built-in integrations. Read the inventory on opening the window. Page changes use the existing snapshot. The lookup never loads another addon, changes settings or saves the list.

Use matching Core and Connect builds for the welcome inventory. Older Core builds without the callback use their unavailable state. The muted suggestions list stays internal. The handshake limits routine access within a shared WoW Lua environment. It cannot isolate globals or prevent another addon from probing WoW directly.

## Settings catalogue

The Settings canvas, welcome inventory and chat hints check the client for each integration. Before a plugin loads, Connect uses the interfaces in its catalog. Once registered, the plugin's own interface list takes precedence. An unknown build cannot trigger a download hint. A package for a different client is unavailable even when its files are present. It has no enable or retry action.

The Settings canvas uses the same product definitions as the welcome inventory and chat hints. The public inventory still returns only installed supported hosts. The catalogue also includes uninstalled choices, a plugin without its host, and independently registered plugins. Match an official plugin by its registered ID. The title alone never grants access to its controls.

After the engine is ready, opening the page captures installation and character enablement from Blizzard metadata. Closing the page discards the snapshot. A relevant addon load invalidates the snapshot while the page is open. Navigation, resizing and plugin status changes reuse the existing snapshot.

A hidden page skips all layout and status writes. Opening it presents the current inventory once. During combat, changes mark the page for a single refresh once combat ends and the page is visible. An unchanged page needs no refresh after combat. Plugin notifications and tracker layout callbacks remain synchronous. No timer polls the page.

A checkbox reflects the registered plugin’s enabled preference. The status shows whether it is running and distinguishes WoW and Connect settings. The checkbox and retry arrow use the current registry handle. Both share a fixed column across pages. Reading the catalogue never starts an adapter or stores a list of installed addons.

- **My Addons** includes a host, a plugin or both. **Incomplete** filters this set down to entries with a confirmed absent dependency on a supported client. Disabled and unknown states do not prove absence.
- **Discover** includes compatible entries where all applicable packages are confirmed absent. Built-in integrations need only the corresponding addon. An unavailable client gets no missing-plugin recommendation.
- WoW-Pro Leveling and QuestieDB are checked for WoW-Pro Guides. DaylightUI also needs its Quests module. Counts distinguish missing and disabled dependencies, with names and states in the tooltip. The manager reads folder metadata only. Individual adapters still check whether the host is ready.

## Direct example

The example uses a fictional host that exposes a revision and a localized target. Keep the handle private to its owner. An actual adapter must connect or disconnect its event callbacks in the lifecycle methods.

```lua
local api = NextConnectAPI
if not api or api.apiMajor ~= 1 then return end
local active
local handle, reason = api.RegisterPlugin({
    id="example.guide", logicalSourceId="guide:example",
    title="Example Guide", version="1.0.0", apiMajor=1, minApiMinor=0,
    upstream={"ExampleGuide"}, capabilities={"targetSource"},
    settings={includeFriendly={kind="boolean", scope="character", default=false}},
}, {
    IsAvailable=function() return type(ExampleGuide)=="table" end,
    OnEnable=function(context) active=context end,
    OnDisable=function() active=nil end,
    GetSnapshot=function(context,request)
        local targets={}
        if ExampleGuide.name then
            targets[1]={targetName=ExampleGuide.name, scope="guide",
                        entityKind="mob", intent="kill"}
        end
        return {revision=ExampleGuide.revision, status="ready", candidates=targets}
    end,
})
if not handle then return nil, reason end
local function changed(revision)
    if active then return active.Invalidate("guide_step", revision) end
end
return changed, function() return api.UnregisterPlugin(handle) end
```

## Registration and updates

- `RegisterPlugin(metadata, adapter)` accepts a unique lowercase dotted ID, logical source, numeric API contract, three-part numeric version, optional title, one to eight host addon names, one supported capability and optional settings. `interfaces` restricts client interface numbers. `minHostVersion` requires a numeric three-part host version. Probe host capabilities with `IsAvailable` even after version checks.
- One active owner per logical ID. Up to 32 registrations. Each activation gets a fresh context. `OnEnable(context)` may return false to reject activation. `OnDisable()` should detach observers and release resources even if activation failed partway. Permanently hooked callbacks must use their original context. Retired callbacks are inert.
- `Invalidate(handle,reason[,revision])` schedules source work, or rechecks a waiting host on a readiness signal. Active adapter callbacks should use `context.Invalidate(reason, revision)`. The engine coalesces requests. Only `ready` with an empty list represents a successful empty result. Read `docs/architecture/e02.md` in the matching Core checkout for scopes, limits and failure handling.
- `SetPluginEnabled(handle,boolean)` persists the account choice unless the engine projects an existing option with its own scope. `RetryPlugin(handle)` rechecks compatibility and activates a fresh generation if possible. `UnregisterPlugin(handle)` retires the handle and owned subscriptions immediately. Protected cleanup and replacement wait until combat ends.
- `GetPluginSettings(handle)` and `context.GetSettings()` return copies. `UpdatePluginSetting(handle,key,value)` validates declared keys and invalidates the owning source. Use `scope="account"` or `"character"` with `kind="boolean"`, `"string"` (120 bytes) or `"integer"` (explicit min/max). Up to 32 keys. Saved data uses schema 1 in `NextConnectDB` and `NextConnectCharacterDB`. A newer schema blocks activation and preserves the data.
- `GetPluginStatus(id)` returns technical state, enabled flag, reason, revision, generation and failure count. `GetPluginSnapshot()` lists only registered plugin IDs and states. Neither returns host versions or installed host inventory. `Subscribe(event,callback[,handle])` returns an unsubscribe function. Supported events are `ENGINE_READY`, `PLUGIN_STATUS` and `SETTINGS_CHANGED`. Use the optional handle to tie cleanup to registration. Listener errors are isolated. Diagnostic output stays local.

## Tracker overlays

A tracker declares `trackerOverlay` and `tracker:example`, with `GetRows()` and `IsCurrent(rowId,questID)` in place of `GetSnapshot`. No artificial target source is needed.

`GetRows()` returns up to 32 visible rows. Each row has a unique string `rowId`, positive `questID`, center coordinates `x,y` relative to UIParent's bottom left and square `size` from 8 to 64 in UIParent units. Optional `level` and `strata` control placement. Never pass frames or script or macro strings. Report an empty list for a detached view.

Call `context.SyncRows()` synchronously from host layout, scroll, resize, row reuse and visibility callbacks. The Core validates row identity again on hover and click. Invalid rows are cleared. During lockdown a secure state driver hides buttons. After combat the adapter supplies fresh geometry. Three consecutive runtime layout failures quarantine the tracker. Core owns the frame pool, click handlers, focus state and macro attributes.


### Row eligibility and lifecycle in E06

Use `context.HasTarget(questID, turnIn)` to decide whether to reserve a slot. Pass `true` for a ready quest with a known turn-in NPC. Pass `false` for an active objective. A missing or expired session returns false. This checks Core's current set of IDs and exposes no quest, frame or database object. Rows can carry the boolean `turnIn` to require the matching role. Providers that omit the role retain v1 behavior.

A tracker may implement three optional hooks.

- `OnTargetsChanged()` asks the host to rebuild affected slots when quests gain or lose targets. Ordinary scroll events do not need this hook.
- `OnCombatStart()` retires transient state and movement handlers. Leave protected operations to Core.
- `OnCombatEnd()` asks the host for a current layout. A host that needs another frame can return no rows and request a sync from its layout callback. If recovery throws, the next bounded recheck first retries that hook.

Connect calls `GetRows()` after the layout or recovery hook. When the host fires nested layout notifications during a hook, Connect reads the finished layout once. Never send a cached action. A recycled row must pass `IsCurrent` immediately before interaction.

## Existing preferences in the alpha

Core may attach a private schema-1 projection during engine registration. It maps specific plugin and logical IDs to validated preferences. A missing mapping leaves Connect's namespaced storage in control. The reserved internal key `$enabled` is separate from plugin setting names. Both the Connect manager and the existing NEXT! controls write a projected option through the same Core preferences object. Its current account or character draft determines scope, including a later decision to share settings. A disabled choice and a zero offset survive reloads and package rollback. Plugins only receive copies from the existing public settings calls.

A host that has loaded but is still initializing may signal readiness through its registered handle. Connect also rechecks waiting adapters on `PLAYER_ENTERING_WORLD`. This event does no extra work for an active adapter. The engine can reserve logical sources for a specific plugin through the private registration channel. A public source registration cannot acquire a reserved slot.

## Guide lookups in the E05 alpha

A guide can use two optional context functions during its own synchronous `GetSnapshot` call. Check both functions in `OnEnable` if your guide depends on them. The initial availability probe has no access to quest data.

- `context.GetQuestTargets(questID, role)` returns a fresh array of localized names. The role `objective` selects active targets, `pickup` selects quest givers for a quest outside the log and `turnin` selects the contacts for a completed quest in the log. Unknown quests yield an empty array.
- `context.ResolveQuestNPC(questID, name, role)` returns a localized name and NPC ID when QuestieDB can verify them. It checks matching quest NPCs first. A nil quest ID requests the name lookup alone.

The functions expire on disable, reject combat and return nil outside the snapshot. A snapshot has up to 192 lookups across the three roles and can return up to 64 candidates. Return names, IDs and normalized coordinates only. The caller never receives Core tables, database records or host macros. Set `explicitFriendly=true` only when the guide identifies a friendly source even though the same name is a native quest target.

## Rare and farming sources in the E07 alpha

RareScanner and SilverDragon target all five clients. ItemTree targets Forever. The engine grants the following functions only after matching the owner, logical ID and live registration handle. `context.IsCurrent()` checks the activation generation. The other functions also reject calls in combat. A retained function cannot act on a newer registration. Host-specific hooks stay in the plugin. Only Core writes macros or creates protected targeting buttons.

| Source | Context and adapter functions |
| --- | --- |
| `rare:rarescanner` | `ZoneMode()` returns the shared search mode. `GetMarks()` and `SaveMarks(marks)` exchange copies of localized character marks. `ProviderRevision()` changes when the optional database changes. `NpcMapPoints(npcID,mapID)` returns normalized map coordinates with a budget of eight queries per frame. `Hover(pulse)` requests a fresh `GetHover(context)` result. `HoverEvent(context,event)` forwards enter, leave and clear. |
| `rare:silverdragon` | `ZoneMode()` selects zone search or the focused rare. The two providers have independent handles, caches and error states. |
| `farm:itemtree` | `SyncImport(context)` updates the unprotected import control. `ImportLabel()` returns the localized tooltip. The control calls `Import()` on a user click. This is the only request with `request.import == true`. |

Rare snapshots have up to 64 candidates and eight normalized points per candidate. The engine groups target names and keeps the individual provenance records. The same refresh supplies the rare action and the master. An explicit click takes a fresh sample. The existing rare option gates both adapters, while Connect allows each to be disabled separately.

The farming adapter returns an empty candidate array. A successful explicit import adds an `imports` array with up to 256 rows. Each row has a safe `name`, sets of up to 64 positive numeric `ids` and 64 text `zones`, and up to 256 optional `points` with a positive `map`, normalized `x` and `y`, and an optional `zone`. The total limit is 4,096 points. Validation and copying are atomic. Empty or failed requests leave saved targets intact. `NextAPI.GetTargetSnapshot("farm")` exposes the current zone's localized targets, capped at 64. It never includes raw imports or the host's UI tables.

## Picker services in the E08 alpha

An E08 Core offers two private picker services at engine registration. Connect advertises `launcherBridge` and `navigation` only with this handshake. Each plugin registers one capability. It does not enter the targeting queue. Its on/off switch uses Connect's account preference. With the optional host absent the native picker and normal targeting stay available.

| Capability | First-party logical source | Adapter entry point |
| --- | --- | --- |
| `launcherBridge` | `launcher:bartender4` | `GetLaunchers(ctx)` returns at most 240 records with a global button name and an optional `horizontal` or `vertical` direction. |
| `navigation` | `navigation:shortestpathforever` | `Navigate(ctx, request)` receives a validated map ID, two 0–1 coordinates and the localized target name. Only literal `true` confirms acceptance. The second return value `"busy"` preserves the existing route warning. |

The current launcher can call `ctx.SyncLaunchers()` after a layout change or button creation. Use `ctx.SyncLaunchers("move")` for intermediate drag positions. A final full update prepares hidden pages. The Core resolves the frames, reads live action attributes and owns the secure arrow. The adapter only tracks the host's public buttons and bar geometry.

`ctx.IsCurrent()` is scoped to one activation. Connect rejects stale calls and requests during combat. Disabling a plugin revokes the service immediately. Protected controls refresh after combat. No navigation requests are queued. Only a deliberate picker click can make a route request. Probing availability, reloading settings, changing zone and enabling the plugin never start or cancel a route.
