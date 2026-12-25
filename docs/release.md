# NEXT! Connect release runbook

**1.0.0 is an alpha development fixture.** No public release is approved.
[The product manifest](../tools/product.json) is authoritative. A null CurseForge
project blocks both release asset attachment and CurseForge upload.

## Local verification

From the repository root, use Python 3.12 with pytest and lupa 2.8, Node 24,
Git, Bash, jq and zip. Use clean local checkouts of
[Gazette 1.5.2](https://github.com/simonjacknine/addongazette/tree/c6fca7b2d9282a7b19005301d7ef22e6469070e7)
and [BigWigs 2.7.0](https://github.com/BigWigsMods/packager/tree/01e8631a69c69d7654c788d152630d5fed9e3812).

```sh
python -m pytest -q tests
python -m tools.preview /path/to/addongazette /path/to/packager
```

The smoke test checks the pins, creates a temporary repository with a local
tag, generates and verifies the provider, packages once, checks the handoff
and prints the English notes and checksum. It removes the temporary checkout
on exit. Release tests exercise the upload protocol against an in-memory
transport. Neither command needs network access or publishing credentials.

## Review a candidate

1. Update the manifest version. Keep German [CHANGELOG.md](../CHANGELOG.md)
   and all `docs/release-xxXX.md` translations aligned. Use one `## [X.Y.Z]`
   heading per release, newest first, matching English category headings
   and one bullet per effect. Apply the pinned
   [patch notes editor](https://github.com/simonjacknine/addongazette/blob/c6fca7b2d9282a7b19005301d7ef22e6469070e7/docs/PATCH_NOTES_EDITOR.md).
   Review the first bullet in each language, including the installation
   requirement. Before stable publication remove the preview label and date
   every current heading as `## [X.Y.Z] - YYYY-MM-DD`. Preserve historical IDs.
2. Run both commands and inspect the Actions preview. Branch pushes and PRs
   run the suite without publishing secrets. The runner labels only its
   disposable checkout. A push uses the pinned BigWigs CLI because the
   composite action skips tagged branch heads. Gazette validates the provider
   in both load orders and all translations. The packaged TOC loads it once.
   The numeric Gazette ID for NextConnect v1.0.0 is 1000000.
3. Check the compatibility set below and record paired Core tests, MCP
   coverage, native tests and translation review for the exact candidate.
   Run the approved controlled end-to-end publishing check before GA. A
   local simulation does not establish remote or game-client behavior.

| Contract | Expected behavior |
| --- | --- |
| Connect 1.0.0 / Connect API 1.0 | No required addon. Wait for NEXT! when alone. |
| NEXT! 2.0 / Engine API 1.0 | Activate compatible services after handshake. Reject an incompatible engine. |
| Plugins and hosts | No bundled adapters or required hosts. Verify each optional plugin separately. |
| Gazette API 1.1 | Optional. Queue notes when Gazette is absent. |

The five candidate client builds and their Interface values live in
`flavors` in the manifest. Recheck them against the supported client feeds.
The version type IDs follow [BigWigs](https://github.com/BigWigsMods/packager/blob/01e8631a69c69d7654c788d152630d5fed9e3812/release.sh#L2903-L2912).
The uploader resolves each exact version and type at publication. Missing,
ambiguous or duplicate IDs stop the upload. These targets do not certify
native testing.

## Enable only after product approval

- Verify the unique Connect repository, folder and new CF project against
  the ecosystem catalog. Set `curseforgeProjectId` to that confirmed number,
  `channel` to `stable` and `uploadStatus` to `approved` in a reviewed change.
  Set repository variables `CURSEFORGE_PROJECT_ID` and `CURSEFORGE_ENABLED=true`.
- Protect `v*` tags against unauthorized creation, deletion and movement.
  Restrict the `curseforge` GitHub environment to reviewed release tags and
  put `CF_API_TOKEN` there only. Require first-release approval. Allow the
  publish job to attach assets and create a reservation ref. Protect existing
  reservations against modification. Ensure release settings permit asset
  attachment after publication.
- Publish a stable GitHub release for the exact reviewed `vX.Y.Z` tag with
  the curated English summary and no attached assets. Tag pushes, drafts,
  prereleases, RC, revision and hotfix suffixes cannot publish. Use the next
  patch version for fixes. Never create a test release to trigger this flow.

## Handoff and recovery

The [workflow](../.github/workflows/release.yml) checks the event SHA and tag,
selects English RELEASE.md, generates Gazette data, runs BigWigs with `-d`
and verifies all ZIPs. Exactly one universal NextConnect folder is allowed.
BigWigs keeps the tag's v in the TOC. Only the distribution filename loses it.
The Actions artifact contains the ZIP, RELEASE.md and SHA256SUMS.txt. Verify
with `sha256sum --check SHA256SUMS.txt` inside the downloaded bundle. ZIP
timestamps may vary across builds. Always use the verified run's bytes.

The separate publisher verifies the same-run artifact against the build's
Gazette digest map, relation and notes digest. It checks the remote release
and commit again, then atomically creates `refs/tags/curseforge/vX.Y.Z/All`.
It verifies GitHub's digest for each attachment before sending one multipart
request containing the same ZIP, all five versions and optional addon-gazette
relation. The release's curseforge.json receipt ties the file ID to the tag,
commit, release ID and SHA-256.

On conflict, timeout or missing receipt, stop. Inspect the reservation,
GitHub assets, job log and CF files, including pending moderation. Reconcile
by digest and file ID before any operator intervention. Never automatically
delete reservations, retry ambiguous uploads or replace published bytes.
Confirm Connect installation, upgrade and removal in the real CF app before
enabling Core 2.0's required relation.
