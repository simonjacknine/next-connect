# Next! Connect integration catalogue

**Goal** — From Settings → AddOns → NEXT! Connect, identify a useful integration, see which part is missing and manage an installed plugin. Keep the 2.0 welcome window read-only.

**Design** — Show a connection status and four counted views. All includes every official entry. My Addons includes a host or its plugin. Incomplete is the actionable subset with a confirmed missing component. Discover includes combinations with neither part installed. The status names the place where a component was disabled. Keep the same status alignment when a checkbox or retry arrow appears. Summarize dependencies by count and list each in the tooltip. Six sections separate guides, trackers, rares and loot, action bars, navigation and built-in support. Other registered plugins remain manageable. Use a two-line row for addon and exact package, each with a separate text status. Put a short benefit first in the tooltip. Use a compact grouped list on small canvases. No downloads, silent enables or new saved settings.

## Implementation and verification

1. Exercise installation, aliases, unavailable clients, unknown values and extra modules in tests/test_catalog.py. Run the tests against the previous UI first.
2. Share one catalogue in IntegrationCatalog.lua across suggestions, the welcome inventory and Settings. Query Blizzard metadata only when the engine is ready. Cache a snapshot for the open page. Read plugin state from the registry. Invalidate on relevant addon loads, opening and combat exit.
3. Replace the flat manager in IntegrationManager.lua. Preserve real handles, retry, paging, mouse wheel, version information and combat guards. Reuse rows and invalidate owned tooltips. Update tests/test_ui.py for the grouped layout and tests/test_connect.py for the new opening behavior.
4. Translate the filters, statuses and benefits in Locale.lua. Keep the template and package manifest in sync. Update README and the localized changelog.
5. Run python -m pytest -q tests in NextConnect, exercise all 13 languages and narrow panels, lint all affected Lua files for the five clients and validate the TOC. Check the preview ZIP with Gazette and BigWigs, then exercise the pinned Core and all 18 plugin packages. No upload.
