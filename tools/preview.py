"""Offline smoke test with pinned local Gazette and BigWigs checkouts."""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from tools import release


def pinned(path, sha):
    path = Path(path).resolve()
    git = ["git", "-C", path]
    if (not (path / ".git").exists()
            or subprocess.check_output([*git, "rev-parse", "HEAD"]).decode().strip() != sha
            or subprocess.check_output([*git, "status", "--porcelain"])):
        sys.exit(f"Expected clean pinned checkout at {path}")
    return path


def preview(gazette, packager):
    gazette = pinned(gazette, "c6fca7b2d9282a7b19005301d7ef22e6469070e7")
    packager = pinned(packager, "01e8631a69c69d7654c788d152630d5fed9e3812")
    p = release.product()
    tag = "v" + p["version"]
    release.check_tag(p, tag)
    release.check_source(p)
    release.check_notes(p)
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / "preview"
        root.mkdir()
        for name in [".pkgmeta", ".gitignore", "LICENSE", "CHANGELOG.md", p["toc"], *p["runtime"]]:
            shutil.copy(name, root)
        for folder in ["docs", "tools", "tests", ".github"]:
            shutil.copytree(folder, root / folder, ignore=shutil.ignore_patterns("__pycache__"))
        env = dict(PATH=os.environ["PATH"], HOME=tmp, PYTHONDONTWRITEBYTECODE="1",
                   GITHUB_OUTPUT=str(Path(tmp) / "outputs"), GAZETTE_MODE="verify-zip",
                   GAZETTE_NAME="NextConnect")

        def run(*cmd):
            subprocess.run(cmd, check=True, cwd=root, env=env)

        run("git", "init", "-q")
        run("git", "add", ".")
        run("git", "-c", "user.name=Preview", "-c", "user.email=preview@invalid",
            "commit", "-qm", "Disposable offline preview")
        run("git", "tag", tag)
        cli = [sys.executable, gazette / "tools/gazette"]
        run(*cli, "release-notes", "--tag", tag, "--changelog", "docs/release-enUS.md",
            "--output", "RELEASE.md")
        options = ["--packager", "bigwigs", "--tag", tag, "--name", p["directory"]]
        run(*cli, "generate", *options, "--content-locale", "deDE", "--locale-alias", "enGB=enUS",
            "--locale-alias", "ptPT=ptBR",
            *(f"--translation={k}={v}" for k, v in release.translations(p).items()))
        run("bash", packager / "release.sh", "-d")
        run(*cli, "verify-zip", ".release/*.zip", *options, "--github-output", env["GITHUB_OUTPUT"])
        run(sys.executable, gazette / "tools/registration.py")
        output = Path(env["GITHUB_OUTPUT"])

        def values():
            return dict(line.split("=", 1) for line in output.read_text().splitlines())

        env.update(TAG=tag, DIGESTS=values()["archive-digests"], RELATION=values()["curseforge-relation"])
        run(sys.executable, "-m", "tools.release", "stage")
        env.update(NOTES_HASH=values()["notes_hash"])
        run(sys.executable, "-m", "tools.publish", "--dry-run")
        print((root / "dist/RELEASE.md").read_text())
        print((root / "dist/SHA256SUMS.txt").read_text())


if __name__ == "__main__":
    preview(*sys.argv[1:])
