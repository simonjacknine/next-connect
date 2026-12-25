"""Offline release contract. No product tags, credentials, or remote calls."""
import hashlib
import json
from pathlib import Path
from zipfile import ZipFile

import pytest

ROOT = Path(__file__).resolve().parents[1]
TAG = "v1.0.0"
ARCHIVE = ".release/NextConnect-v1.0.0.zip"
NAME = "NextConnect-1.0.0.zip"
RELATION = {"slug": "addon-gazette", "type": "optionalDependency"}
SHA = "a" * 40


def test_product_identity_and_dependency_direction():
    path = ROOT / "tools/product.json"
    assert path.is_file(), "No product manifest for independent packaging"
    product = json.loads(path.read_text())
    assert product["repository"] == "simonjacknine/next-connect"
    assert product["repositoryId"] == 1508638491
    assert product["requiredProductIds"] == []
    assert product["runtimeEngineHandshake"] == {"next": {"major": 1, "minMinor": 0}}


@pytest.fixture
def product():
    from tools import release
    return release.product()


@pytest.mark.parametrize("tag", ["1.0.0", "v01.0.0", "v1.0.0-rc1", "v1.0.0-hotfix",
                                  "v1.0.0-r2", "v1.0.0\n", "v1.0.1", "v1.0.0/All"])
def test_only_exact_manifest_tag(product, tag):
    from tools import release
    with pytest.raises(ValueError):
        release.check_tag(product, tag)


def test_partial_translation_is_rejected(product, tmp_path, monkeypatch):
    from tools import release
    import shutil
    shutil.copytree(ROOT / "docs", tmp_path / "docs")
    shutil.copy(ROOT / "CHANGELOG.md", tmp_path)
    monkeypatch.chdir(tmp_path)
    release.check_notes(product)
    with Path("docs/release-enUS.md").open("a") as f:
        f.write("\n- Extra change\n")
    with pytest.raises(ValueError):
        release.check_notes(product)


@pytest.fixture
def package(product, tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)
    Path(".release").mkdir()
    files = {f: b"-- module\n" for f in product["runtime"]}
    files["GazetteProvider.lua"] = b"-- provider\n"
    files["LICENSE"] = (ROOT / "LICENSE").read_bytes()
    files["NextConnect.toc"] = (
        "## Interface: 11509, 20506, 50504, 16001, 120107\n## Version: v1.0.0\n"
        + "\n".join(product["runtime"] + ["GazetteProvider.lua"]) + "\n"
    ).encode()
    for name, data in files.items():
        Path(name).write_bytes(data)
    Path("RELEASE.md").write_text("### Added\n\n- Install **NEXT! Connect**.\n")
    Path("docs").mkdir()
    Path("docs/release-enUS.md").write_text(
        "## [1.0.0]\n\n### Added\n\n- Install **NEXT! Connect**.\n\n## [0.9.0]\n\n- Old notes\n")
    return files


def archive(files):
    with ZipFile(ARCHIVE, "w") as z:
        z.writestr("NextConnect/", b"")
        for name, data in files.items():
            z.writestr("NextConnect/" + name, data)
    return {ARCHIVE: hashlib.sha256(Path(ARCHIVE).read_bytes()).hexdigest()}


def test_verified_bytes_survive_handoff(product, package):
    from tools import release
    digests = archive(package)
    notes_hash = release.stage(product, TAG, digests, RELATION)
    assets = release.load_assets(product, TAG, digests, RELATION, notes_hash)
    assert assets[NAME] == Path(ARCHIVE).read_bytes()
    assert assets["SHA256SUMS.txt"] == (digests[ARCHIVE] + "  " + NAME + "\n").encode()
    for name in assets:
        path = Path("dist") / name
        path.write_bytes(b"tampered")
        with pytest.raises(ValueError):
            release.load_assets(product, TAG, digests, RELATION, notes_hash)
        path.write_bytes(assets[name])


@pytest.mark.parametrize("bad", ["LICENSE", "Questie.lua", "../QuestTargets/X.lua",
                                 "GazetteProvider.lua", "Init.lua", "version", "interface",
                                 "required", "duplicate", "relation", "digest", "extra ZIP"])
def test_reject_unsafe_package(product, package, bad):
    from tools import release
    toc = "NextConnect.toc"
    if bad == "LICENSE":
        del package[bad]
    elif bad.endswith(".lua"):
        package[bad] = b"-- unexpected"
    elif bad == "version":
        package[toc] = package[toc].replace(b"v1.0.0", b"@project-version@")
    elif bad == "interface":
        package[toc] = package[toc].replace(b"16001", b"16000")
    elif bad == "required":
        package[toc] += b"## Dependencies: QuestTargets\n"
    elif bad == "duplicate":
        package[toc] += b"GazetteProvider.lua\n"
    elif bad == "extra ZIP":
        Path(".release/other.zip").touch()
    digests = archive(package)
    if bad == "digest":
        digests[ARCHIVE] = "0" * 64
    relation = dict(RELATION, type="requiredDependency") if bad == "relation" else RELATION
    with pytest.raises(ValueError):
        release.stage(product, TAG, digests, relation)
    assert not Path("dist").exists()


def test_alpha_is_blocked_even_with_publishing_enabled(product):
    from tools import publish
    with pytest.raises(ValueError):
        publish.authorize(dict(product, curseforgeProjectId=None),
                          TAG, {"CURSEFORGE_ENABLED": "true"}, {})


@pytest.fixture
def authorized(product):
    product.update(channel="stable", uploadStatus="approved", curseforgeProjectId=111)
    env = dict(GITHUB_REPOSITORY="simonjacknine/next-connect", GITHUB_REPOSITORY_ID="1508638491",
               GITHUB_REF="refs/tags/v1.0.0", GITHUB_REF_PROTECTED="true", GITHUB_SHA=SHA,
               GITHUB_EVENT_NAME="release", CURSEFORGE_ENABLED="true", CURSEFORGE_PROJECT_ID="111")
    event = {"action": "published", "release": {"tag_name": TAG, "draft": False,
                                               "prerelease": False, "id": 29}}
    return product, env, event


@pytest.mark.parametrize("key,bad", [
    ("GITHUB_REPOSITORY", "other/next-connect"), ("GITHUB_REPOSITORY_ID", "1"),
    ("GITHUB_REF", "refs/heads/main"), ("GITHUB_REF_PROTECTED", "false"),
    ("GITHUB_EVENT_NAME", "push"), ("CURSEFORGE_ENABLED", ""), ("CURSEFORGE_PROJECT_ID", "9"),
    ("channel", "alpha"), ("uploadStatus", "blocked"), ("curseforgeProjectId", None),
    ("prerelease", True), ("draft", True), ("tag_name", "v1.0.0-rc"), ("action", "created"),
])
def test_event_or_mapping_mismatch(authorized, key, bad):
    from tools import publish
    p, env, event = authorized
    next(obj for obj in [p, env, event, event["release"]] if key in obj)[key] = bad
    with pytest.raises(ValueError):
        publish.authorize(p, TAG, env, event)


VERSIONS = [{"name": name, "gameVersionTypeID": kind, "id": index}
            for index, (name, kind) in enumerate([("1.15.9", 67408), ("2.5.6", 73246),
                                                  ("5.5.4", 79434), ("1.60.1", 88568),
                                                  ("12.1.7", 517)], 1)]


@pytest.mark.parametrize("rows", [VERSIONS[1:], VERSIONS + VERSIONS[:1],
                                   VERSIONS[:-1] + [dict(VERSIONS[-1], id=1)],
                                   VERSIONS[:-1] + [dict(VERSIONS[-1], gameVersionTypeID=1)]])
def test_no_guessing_game_versions(product, rows):
    from tools import publish
    with pytest.raises(ValueError):
        publish.game_versions(product, rows)


@pytest.mark.parametrize("failure", [None, "moved", "assets", "changed", "bad digest", "lost reply"])
def test_one_exact_upload_and_permanent_reservation(authorized, package, monkeypatch, failure):
    from tools import release, publish
    from email.parser import BytesParser
    from email.policy import default
    p, env, event = authorized
    release_id = publish.authorize(p, TAG, env, event)
    digests = archive(package)
    notes_hash = release.stage(p, TAG, digests, RELATION)
    assets = release.load_assets(p, TAG, digests, RELATION, notes_hash)
    uploaded = {}
    sent = []
    reservations = set()

    def server(host, path, body=None, mime="application/json"):
        if path.endswith("/game/versions"):
            return VERSIONS
        if "/releases/tags/" in path:
            return dict(event["release"], assets=[{}] if failure == "assets" else [],
                        id=30 if failure == "changed" else 29)
        if "/commits/" in path:
            return {"sha": "b" * 40 if failure == "moved" else SHA}
        if path.endswith("/git/refs"):
            ref = json.loads(body)["ref"]
            if ref in reservations:
                raise ValueError("reserved")
            reservations.add(ref)
            return {"ref": ref}
        if host == "uploads.github.com":
            name = path.split("?name=")[1]
            uploaded[name] = body
            if failure == "bad digest":
                return {"state": "uploaded", "digest": "sha256:" + "0" * 64}
            return {"state": "uploaded", "digest": "sha256:" + hashlib.sha256(body).hexdigest()}
        assert host == "wow.curseforge.com" and path == "/api/projects/111/upload-file"
        assert reservations and uploaded == assets
        msg = BytesParser(policy=default).parsebytes(b"Content-Type: " + mime.encode() + b"\r\n\r\n" + body)
        metadata, file = msg.iter_parts()
        sent.append((json.loads(metadata.get_payload(decode=True)), file.get_payload(decode=True)))
        if failure == "lost reply":
            raise ValueError("timeout")
        return {"id": 432}

    monkeypatch.setattr(publish, "request", server)
    if failure:
        with pytest.raises(ValueError):
            publish.send(p, TAG, SHA, release_id, assets, RELATION)
        if failure in ("moved", "assets", "changed"):
            assert not reservations and not uploaded and not sent
            return
        assert reservations and len(sent) == int(failure == "lost reply")
    else:
        publish.send(p, TAG, SHA, release_id, assets, RELATION)
    with pytest.raises(ValueError, match="reserved"):
        publish.send(p, TAG, SHA, release_id, assets, RELATION)
    if failure:
        assert len(sent) == int(failure == "lost reply")
        return
    assert len(sent) == 1
    metadata, content = sent[0]
    assert content == Path(ARCHIVE).read_bytes()
    assert metadata["relations"] == {"projects": [RELATION]}
    assert metadata["gameVersions"] == [1, 2, 3, 4, 5]
    assert metadata["releaseType"] == "release"
    assert metadata["changelog"] == Path("RELEASE.md").read_text()
    assert json.loads(uploaded["curseforge.json"])["fileId"] == 432


def test_real_source_contract(product):
    from tools import release
    release.check_source(product)


@pytest.mark.parametrize("bad", ["required-dependencies:\n  - questie", "optional-dependencies:\n  - other",
                                 "externals:\n  Libs: other"])
def test_pkgmeta_cannot_silently_add_relations(product, bad, tmp_path, monkeypatch):
    from tools import release
    monkeypatch.chdir(tmp_path)
    Path(".pkgmeta").write_text((ROOT / ".pkgmeta").read_text() + bad + "\n")
    Path("NextConnect.toc").write_bytes((ROOT / "NextConnect.toc").read_bytes())
    with pytest.raises(ValueError):
        release.check_source(product)


def test_temporary_preview_only(tmp_path):
    import subprocess
    import sys
    result = subprocess.run([sys.executable, "-m", "tools.preview", str(tmp_path), str(tmp_path)],
                            cwd=ROOT, capture_output=True, text=True)
    assert result.returncode and "pinned checkout" in result.stderr
    assert not list(tmp_path.iterdir())


def test_unapproved_or_null_project_cannot_publish(authorized):
    from tools import publish
    p, env, event = authorized
    for target in [None, 0, False, 1709717]:
        with pytest.raises(ValueError):
            publish.authorize(dict(p, curseforgeProjectId=target), TAG,
                              dict(env, CURSEFORGE_PROJECT_ID=str(target)), event)


def test_current_notes_only(product, package):
    from tools import release
    digests = archive(package)
    Path("RELEASE.md").write_text("## Unreleased\n\n- Raw commit log")
    with pytest.raises(ValueError):
        release.stage(product, TAG, digests, RELATION)
