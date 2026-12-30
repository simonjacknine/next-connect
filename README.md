<h1 align="center">
  <img src="https://raw.githubusercontent.com/simonjacknine/next/f8ca33fbacf14aca8d17c324d366c4e4a03fdace/docs/images/next.png" width="88" height="88" alt=""><br>
  Next! Connect
</h1>

<p align="center">
  <strong>Manage your Next! integrations in one place.</strong><br>
  See which plugins are active, switch them on or off and retry a connection in game.
</p>

<p align="center">
  <a href="https://github.com/simonjacknine/next/issues/156"><img src="https://img.shields.io/badge/Next%21_2.0-alpha-2563eb?logo=github" height="20" alt="Next! 2.0 alpha"></a>
  <a href="#installation"><img src="https://img.shields.io/badge/WoW-5_clients-965b13" height="20" alt="5 clients"></a>
  <a href="https://github.com/simonjacknine/next-connect"><img src="https://img.shields.io/badge/Connect_API-v1-17756a" height="20" alt="Connect API version 1"></a>
  <a href="https://github.com/simonjacknine/addongazette"><img src="https://simonjacknine.github.io/addongazette/addons/badge.svg" height="20" alt="Addon Gazette supported"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/simonjacknine/next-connect?color=64748b" height="20" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#installation"><strong>Installation</strong></a> ·
  <a href="#next-20-compatibility"><strong>2.0 compatibility</strong></a> ·
  <a href="https://github.com/simonjacknine/next">Next!</a> ·
  <a href="https://github.com/simonjacknine/next/issues/156">2.0 roadmap</a> ·
  <a href="https://github.com/simonjacknine/next-connect/tree/codex/issue-156-e09-distribution">Source code</a> ·
  <a href="https://github.com/simonjacknine/next-connect/issues">Report a problem</a>
</p>

> [!IMPORTANT]
> **Development alpha.** Use a separate WoW profile and matching test packages. If you play with [Next! 1.9.x](https://github.com/simonjacknine/next/releases/latest), keep your existing setup.

## Installation

1. Close WoW and back up your addon folders and SavedVariables.
2. Replace only the Next! folders you are updating. In the client test downloads, open the outer ZIP, then the ZIP under `01-Basis`. Extract **NextConnect** and **QuestTargets** from the same Next! 2.0 test set into `Interface/AddOns`. Check for `NextConnect/NextConnect.toc` and `QuestTargets/QuestTargets.toc`.
3. Extract any [compatible plugins](#next-20-compatibility) from `02-Optional` into `Interface/AddOns`. Keep their original addons installed.
4. Enable both base addons and your plugins. Open **Settings → AddOns → Next! Connect** or type `/nextconnect`.

**Missing dependency?** Install or enable Next! Connect for that character and restart WoW. Check the folder paths above if Next! cannot start. A missing dependency can prevent its in-game help from opening.

Connect gives one chat hint per account when a supported addon is running without its optional plugin. To silence a hint for one addon, type `/nextconnect mute Questie`. Use `/nextconnect unmute Questie` to allow a new hint on the next login. You can use the addon name or folder name.

Connect loads first. Next! provides the targeting button, keybinds and macros. The base pair handles native quest targets on Retail, Classic Era, Burning Crusade Classic, Mists of Pandaria Classic and WoW Forever.

## Browse integrations

Open **/nextconnect** and hover over an entry for a short example. The first line shows the addon, the second shows the exact plugin you need. Use the checkbox to turn a registered plugin on or off in Connect. **Disabled in WoW** means you need to enable it in the AddOns menu. **Disabled in Connect** means you can check the box here. If you see the circular arrow, use it to retry the connection. Hover over the dependency count to see the individual names and states.

| View | What you see |
| --- | --- |
| All | Every supported integration, grouped by category. |
| My Addons | An addon, its plugin or both are installed. |
| Incomplete | The subset of My Addons missing a required component. |
| Discover | Neither component is installed. These choices are optional. |

Use the category list, mouse wheel or page buttons to browse. On smaller panels, categories appear as section headings. Connect marks unsupported integrations **Incompatible** and excludes them from **Incomplete**, **Discover** and chat suggestions. If the client cannot confirm installation, Connect shows **Unknown**.

If an integration is paused after an error, fix the problem and click the **Retry** arrow outside combat.

<!-- next-compatibility:start -->
## Next! 2.0 compatibility

**Start with Next! and Next! Connect on every client.** For quest and spawn data on Forever, Classic Era, TBC and Mists, also install the matching QuestieDB. Retail uses the game’s quest log.

Find your addon below and read across to your client. For example, to use your current RestedXP step, keep RestedXP and add **Next! for RestedXP**. Skip plugins for addons you don’t use.

**✓** Available in the test package · ✓\* Provisional · **–** Unavailable for this client

| Integration | Forever | Era | TBC | Mists | Retail |
| --- | :---: | :---: | :---: | :---: | :---: |
| **Leveling guides** |  |  |  |  |  |
| [Adventure Guide Forever](https://github.com/simonjacknine/next-for-adventureguideforever) | ✓ | – | – | – | – |
| [Follow The Arrow](https://github.com/simonjacknine/next-for-followthearrow) | ✓ | ✓ | – | – | – |
| [Guidelime](https://github.com/simonjacknine/next-for-guidelime) | ✓ | ✓ | ✓ | ✓ | – |
| [OpenXP](https://github.com/simonjacknine/next-for-openxp) | ✓ | ✓ | – | – | – |
| [Polestar](https://github.com/simonjacknine/next-for-polestar) | ✓ | – | – | – | – |
| [RestedXP](https://github.com/simonjacknine/next-for-restedxp) | ✓ | ✓ | ✓ | ✓ | ✓* |
| [WoW-Pro Guides](https://github.com/simonjacknine/next-for-wowproguides) | ✓ | ✓ | ✓ | ✓ | – |
| **Quest trackers** |  |  |  |  |  |
| [DaylightUI](https://github.com/simonjacknine/next-for-daylightui) | ✓ | – | – | – | ✓ |
| [EllesmereUI](https://github.com/simonjacknine/next-for-ellesmereui) | ✓ | – | – | – | ✓ |
| [FlareUI](https://github.com/simonjacknine/next-for-flareui) | ✓ | – | – | – | – |
| [OneMoreQuest](https://github.com/simonjacknine/next-for-onemorequest) | ✓ | – | – | – | – |
| [Questie](https://github.com/simonjacknine/next-for-questie) | ✓ | ✓ | ✓ | ✓ | – |
| [Queston Forever](https://github.com/simonjacknine/next-for-questonforever) | ✓ | – | – | – | – |
| **Rares and loot** |  |  |  |  |  |
| [ItemTree](https://github.com/simonjacknine/next-for-itemtree) | ✓ | – | – | – | – |
| [RareScanner](https://github.com/simonjacknine/next-for-rarescanner) | ✓ | ✓ | ✓ | ✓ | ✓ |
| [SilverDragon](https://github.com/simonjacknine/next-for-silverdragon) | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Action bars** |  |  |  |  |  |
| [Bartender4](https://github.com/simonjacknine/next-for-bartender4) | ✓ | ✓ | ✓ | ✓ | ✓ |
| **Navigation** |  |  |  |  |  |
| [Shortest Path Forever](https://github.com/simonjacknine/next-for-shortest-path-forever) | ✓ | – | – | – | – |
| **Optional plugins** | **18** | **9** | **7** | **7** | **6** |

\* **RestedXP on Retail** still needs an in-game check with a loaded guide. The totals include this test case. All checks so far are based on package and Lua tests.

**Also check**

- QuestieDB and Addon Gazette work without a plugin. The Questie tracker has its own plugin.
- WoW-Pro Guides needs WoW-Pro Leveling and QuestieDB. Enable the Quests module for DaylightUI or the Quest Tracker module for EllesmereUI.
- Type `/nextconnect` to see which addons and plugins are installed, disabled or missing.
<!-- next-compatibility:end -->

## Support

Run `/nextconnect status Questie` in the current Connect build. Replace Questie with the affected addon folder name.
In your public [issue](https://github.com/simonjacknine/next-connect/issues/new), share **only the affected status line**, the client build, relevant versions and steps to reproduce the problem.
On older versions, copy just that line from `/nextconnect status`. Hide chat, names and paths in screenshots. Keep full status lists, debug output, deletion codes and SavedVariables private.

[Feedback privacy and deletion](https://feedback.jacknine.org/privacy)

<details>
<summary><strong>Rollback and development</strong></summary>

Close WoW before switching versions. Remove the alpha folders and restore your original addon folders. Keep your SavedVariables backup until you have checked your settings in game.

- [Source and tests](https://github.com/simonjacknine/next-connect/tree/codex/issue-156-e09-distribution) · [Changes](https://github.com/simonjacknine/next-connect/blob/codex/issue-156-e09-distribution/docs/release-enUS.md)
- [Technical reference](https://github.com/simonjacknine/next-connect/blob/codex/issue-156-e09-distribution/docs/api.md) · [Release checks](https://github.com/simonjacknine/next-connect/blob/codex/issue-156-e09-distribution/docs/release.md)
- [License](LICENSE) · [Report a problem with the base addon](https://github.com/simonjacknine/next/issues)

Run `python -m pytest -q tests` from the development checkout with pytest and Lupa installed.

</details>
