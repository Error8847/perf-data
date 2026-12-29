    #!/usr/bin/env python3
"""Build the static SANS PIB index used by the ON-COURSE web app.

This script deliberately fetches the index and checks the two selected PDFs,
but does not parse NOTAM. The app's existing browser-side PDF parser remains
the single parser used for display and localStorage storage.
"""
from __future__ import annotations

import json
import re
import sys
import time
import urllib.request
from pathlib import Path, PurePosixPath

API = "https://api.sans.com.sa/ccms/AIM/PIB/get"
PDF_ROOT = "https://aimss.sans.com.sa/assets/PIBFiles/"
USER_AGENT = "ON-COURSE-NOTAM-index/1.0"


def request(url: str, accept: str) -> urllib.request.Request:
    return urllib.request.Request(
        url,
        headers={
            "Accept": accept,
            "User-Agent": USER_AGENT,
            # SANS occasionally closes a keep-alive connection during a probe.
            "Connection": "close",
        },
    )


def open_with_retries(url: str, accept: str, timeout: int):
    last_error = None
    for attempt in range(3):
        try:
            return urllib.request.urlopen(
                request(url, accept), timeout=timeout
            )
        except Exception as error:  # network errors are retried, not hidden
            last_error = error
            if attempt < 2:
                time.sleep(2 * (attempt + 1))
    raise last_error


def labels(entry: dict) -> str:
    return " ".join(
        str(item.get("name", ""))
        for item in entry.get("labels", [])
        if isinstance(item, dict)
    )


def pdf_name(entry: dict) -> str | None:
    value = entry.get("content")
    if not isinstance(value, str):
        return None
    # Never allow a remote value to escape the PIBFiles directory.
    name = PurePosixPath(value).name
    return name if re.fullmatch(r"[A-Za-z0-9_-]+\.pdf", name, re.I) else None


def choose_bulletins(data: list) -> tuple[dict, dict]:
    # This is the same ordering and label selection used by wx.js pull().
    entries = [
        item
        for item in data
        if isinstance(item, dict) and item.get("status") is not False
    ]
    entries.sort(key=lambda item: str(item.get("createdOn", "")), reverse=True)

    def pick(predicate) -> dict | None:
        return next(
            (
                item
                for item in entries
                if pdf_name(item) and predicate(labels(item))
            ),
            None,
        )

    saudi = pick(lambda name: re.match(r"^PIB", name) is not None)
    international = pick(lambda name: "INTL" in name)
    if saudi is None or international is None:
        raise RuntimeError(
            "SANS did not return both a PIB and an INTL PIB PDF entry"
        )
    return saudi, international


def check_pdf(entry: dict) -> str:
    name = pdf_name(entry)
    if name is None:
        raise RuntimeError("unsafe or missing PDF filename")
    url = PDF_ROOT + name
    with open_with_retries(url, "application/pdf", 45) as response:
        if response.status != 200:
            raise RuntimeError(f"PDF returned HTTP {response.status}: {name}")
        if response.read(5) != b"%PDF-":
            raise RuntimeError(f"PDF response is not a PDF: {name}")
    return url


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: fetch_pib_index.py OUTPUT_PATH")
    output = Path(sys.argv[1])

    with open_with_retries(API, "application/json", 30) as response:
        if response.status != 200:
            raise RuntimeError(f"PIB index returned HTTP {response.status}")
        payload = json.load(response)
    data = payload.get("data") if isinstance(payload, dict) else None
    if not isinstance(data, list):
        raise RuntimeError("PIB index response has no data array")

    selected = choose_bulletins(data)
    for kind, entry in zip(("SAUDI", "INTL"), selected):
        url = check_pdf(entry)
        print(f"{kind}: {pdf_name(entry)}; reachable: {url}")

    # Write only the two validated entries. This keeps the snapshot small and
    # prevents an unvalidated newer entry from being selected by the app.
    # Omitting the API's changing timeStamp also avoids empty Git commits.
    temporary = output.with_name(output.name + ".tmp")
    try:
        output.parent.mkdir(parents=True, exist_ok=True)
        temporary.write_text(
            json.dumps({"data": list(selected)}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        temporary.replace(output)
    finally:
        if temporary.exists():
            temporary.unlink()
    print(f"wrote {output}")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(f"NOTAM index update failed: {error}", file=sys.stderr)
        sys.exit(1)

    
