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
  <a href="https://github.com/simonjacknine/next">Next!</a> ·
  <a href="https://github.com/simonjacknine/next/issues/156">2.0 roadmap</a> ·
  <a href="https://github.com/simonjacknine/next-connect/tree/codex/issue-156-e03-connect">Source code</a> ·
  <a href="https://github.com/simonjacknine/next-connect/issues">Report a problem</a>
</p>

> [!IMPORTANT]
> **Development alpha.** Use a separate WoW profile and matching test packages. If you play with [Next! 1.9.x](https://github.com/simonjacknine/next/releases/latest), keep your existing setup.

## Installation

1. Close WoW and back up your addon folders and SavedVariables.
2. Extract **NextConnect** and **QuestTargets** from the same Next! 2.0 test set into `Interface/AddOns`. Check for `NextConnect/NextConnect.toc` and `QuestTargets/QuestTargets.toc`.
3. Enable both addons and open **Settings → AddOns → Next! Connect** or type `/nextconnect`.

Connect loads first. Next! provides the targeting button, keybinds and macros. The base pair handles native quest targets on Retail, Classic Era, Burning Crusade Classic, Mists of Pandaria Classic and WoW Forever.

## Optional integrations

| Plugin | What it adds | Pilot client |
| --- | --- | --- |
| [Next! for OpenXP](https://github.com/simonjacknine/next-for-openxp) | Target enemies and NPCs from your current guide step. | WoW Forever |
| [Next! for Questie](https://github.com/simonjacknine/next-for-questie) | Target and focus quests from the Questie tracker. | WoW Forever |

Install the host addon and its matching plugin for each integration you want. [See the pilot checklist](https://github.com/simonjacknine/next/blob/f8ca33fbacf14aca8d17c324d366c4e4a03fdace/docs/architecture/e04.md).

## Reading the status

| What you see | What to do |
| --- | --- |
| Waiting for Next! | Enable the matching Next! 2.0 build and reload. |
| Missing host | Install or enable the addon named in the manager. |
| Incompatible | Check the game client and the versions of all three packages. |
| Paused after an error | Correct the problem and choose **Retry**. |

Changes that affect protected buttons finish after combat.

## Support

Run `/nextconnect status Questie` in the current Connect build. Replace Questie with the affected addon folder name.
In your public [issue](https://github.com/simonjacknine/next-connect/issues/new), share **only the affected status line**, the client build, relevant versions and steps to reproduce the problem.
On older versions, copy just that line from `/nextconnect status`. Hide chat, names and paths in screenshots. Keep full status lists, debug output, deletion codes and SavedVariables private.

[Feedback privacy and deletion](https://feedback.jacknine.org/privacy)

<details>
<summary><strong>Rollback and development</strong></summary>

Close WoW before switching versions. Remove the alpha folders and restore your original addon folders. Keep your SavedVariables backup until you have checked your settings in game.

- [Source and tests](https://github.com/simonjacknine/next-connect/tree/codex/issue-156-e03-connect) · [Changes](https://github.com/simonjacknine/next-connect/blob/codex/issue-156-e03-connect/docs/release-enUS.md)
- [Technical reference](https://github.com/simonjacknine/next-connect/blob/codex/issue-156-e03-connect/docs/api.md) · [Release checks](https://github.com/simonjacknine/next-connect/blob/codex/issue-156-e03-connect/docs/release.md)
- [License](LICENSE) · [Report a problem with the base addon](https://github.com/simonjacknine/next/issues)

Run `python -m pytest -q tests` from the development checkout with pytest and Lupa installed.

</details>
