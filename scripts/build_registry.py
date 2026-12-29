#!/usr/bin/env python3
"""Index the atlas exports that ggsegverse atlas packages attach to their releases.

Every atlas package runs the `export-python-atlas` workflow from
ggsegverse/.github on release, which attaches one `{name}.parquet` per
atlas. This script finds the newest such release per repository
and writes registry.json for ggsegpy's fetch_atlas(). Entries whose
repository has no export yet are kept as they were.
"""

import json
import os
import sys
from pathlib import Path

import requests

ORG = "ggsegverse"
API = "https://api.github.com"
REGISTRY = Path("registry.json")
# ggseg* repositories that are not atlas packages but may carry parquet releases.
NOT_ATLAS_PACKAGES = {"ggsegpy-data", "ggsegpy", "ggseg.meshes", "ggseg.formats"}

session = requests.Session()
session.headers["Accept"] = "application/vnd.github+json"
if token := os.environ.get("GITHUB_TOKEN"):
    session.headers["Authorization"] = f"Bearer {token}"


def paginate(url, **params):
    params = {"per_page": 100, **params}
    while url:
        resp = session.get(url, params=params, timeout=30)
        resp.raise_for_status()
        yield from resp.json()
        url = resp.links.get("next", {}).get("url")
        params = {}


def exported_release(repo):
    for release in paginate(f"{API}/repos/{ORG}/{repo}/releases"):
        if release["draft"] or release["prerelease"]:
            continue
        assets = [a for a in release["assets"] if a["name"].endswith(".parquet")]
        if assets:
            return release, assets
    return None, []


def entry(repo, release, assets):
    return {
        "version": release["tag_name"].removeprefix("v"),
        "sha": release["target_commitish"],
        "title": repo["description"] or repo["name"],
        "description": repo["description"] or "",
        "exported": True,
        "release_tag": release["tag_name"],
        "release_url": release["html_url"],
        "files": [
            {
                "name": a["name"],
                "url": a["browser_download_url"],
                "sha256": a["digest"].removeprefix("sha256:")
                if a.get("digest")
                else None,
                "size": a["size"],
            }
            for a in sorted(assets, key=lambda a: a["name"])
        ],
    }


def main():
    registry = json.loads(REGISTRY.read_text()) if REGISTRY.exists() else {}
    found = 0
    for repo in paginate(f"{API}/orgs/{ORG}/repos", type="public"):
        if not repo["name"].startswith("ggseg") or repo["archived"]:
            continue
        if repo["name"] in NOT_ATLAS_PACKAGES:
            continue
        release, assets = exported_release(repo["name"])
        if release is None:
            continue
        registry[repo["name"]] = entry(repo, release, assets)
        found += 1
        print(f"{repo['name']}: {release['tag_name']} ({len(assets)} files)")

    REGISTRY.write_text(json.dumps(registry, indent=2))
    print(f"Indexed {found} exported atlas packages into {REGISTRY}", file=sys.stderr)


if __name__ == "__main__":
    main()
