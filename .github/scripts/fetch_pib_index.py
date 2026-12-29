    #!/usr/bin/env python3
"""Build static SANS PIB metadata and parsed NOTAM JSON for the app.

The workflow downloads both selected PDFs, extracts their text with PyMuPDF,
and parses the NOTAM records on the runner.  The browser therefore only needs
to read the resulting same-origin JSON; it does not need a PDF parser.
"""
from __future__ import annotations

import datetime as dt
import json
import re
import sys
import time
import urllib.request
from pathlib import Path, PurePosixPath

try:
    import pymupdf
except ImportError:  # compatibility with older PyMuPDF installations
    import fitz as pymupdf

API = "https://api.sans.com.sa/ccms/AIM/PIB/get"
PDF_ROOT = "https://aimss.sans.com.sa/assets/PIBFiles/"
USER_AGENT = "ON-COURSE-NOTAM-index/2.0"
MON = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]


def request(url: str, accept: str) -> urllib.request.Request:
    return urllib.request.Request(
        url,
        headers={
            "Accept": accept,
            "User-Agent": USER_AGENT,
            "Connection": "close",
        },
    )


def open_with_retries(url: str, accept: str, timeout: int):
    last_error = None
    for attempt in range(3):
        try:
            return urllib.request.urlopen(request(url, accept), timeout=timeout)
        except Exception as error:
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
    # Do not allow a remote value to escape the PIBFiles directory.
    name = PurePosixPath(value).name
    return name if re.fullmatch(r"[A-Za-z0-9_-]+\.pdf", name, re.I) else None


def choose_bulletins(data: list) -> tuple[dict, dict]:
    entries = [
        item
        for item in data
        if isinstance(item, dict) and item.get("status") is not False
    ]
    entries.sort(key=lambda item: str(item.get("createdOn", "")), reverse=True)

    def pick(predicate) -> dict | None:
        return next(
            (item for item in entries if pdf_name(item) and predicate(labels(item))),
            None,
        )

    saudi = pick(lambda name: re.match(r"^PIB", name) is not None)
    international = pick(lambda name: "INTL" in name)
    if saudi is None or international is None:
        raise RuntimeError("SANS did not return both a PIB and an INTL PIB PDF entry")
    return saudi, international


def download_pdf(entry: dict) -> tuple[bytes, str]:
    name = pdf_name(entry)
    if name is None:
        raise RuntimeError("unsafe or missing PDF filename")
    url = PDF_ROOT + name
    with open_with_retries(url, "application/pdf", 60) as response:
        if response.status != 200:
            raise RuntimeError(f"PDF returned HTTP {response.status}: {name}")
        data = response.read()
    if not data.startswith(b"%PDF-"):
        raise RuntimeError(f"PDF response is not a PDF: {name}")
    return data, url


def extract_pdf_text(data: bytes, name: str) -> str:
    try:
        document = pymupdf.open(stream=data, filetype="pdf")
        try:
            if document.needs_pass:
                raise RuntimeError(f"PDF is password protected: {name}")
            return "\n".join(page.get_text() for page in document)
        finally:
            document.close()
    except RuntimeError:
        raise
    except Exception as error:
        raise RuntimeError(f"Could not extract text from {name}: {error}") from error


def pt(value: str) -> int:
    """Convert the bulletin's UTC date/time to milliseconds since epoch."""
    match = re.match(r"^(\d\d) ([A-Z]{3}) (\d{4}) (\d\d):(\d\d)", value)
    if not match:
        return 0
    day, month, year, hour, minute = match.groups()
    try:
        value = dt.datetime(
            int(year), MON.index(month) + 1, int(day), int(hour), int(minute),
            tzinfo=dt.timezone.utc,
        )
        return int(value.timestamp() * 1000)
    except (ValueError, IndexError):
        return 0


def parse_pib(text: str) -> list[dict]:
    """Parse the line-oriented SANS PIB format used by the browser parser."""
    items: list[dict] = []
    aerodrome = None
    fir = None
    buffer: list[str] = []
    lines = [
        line.strip()
        for line in text.splitlines()
        if line.strip() and not re.fullmatch(r"\d+ / \d+", line.strip())
    ]
    active = False
    i = 0
    while i < len(lines):
        line = lines[i]
        header = re.match(r"^(AERODROME|FIR): ([A-Z]{4}) \(", line)
        if header:
            active = True
            aerodrome = None if header.group(1) == "FIR" else header.group(2)
            fir = header.group(2) if header.group(1) == "FIR" else None
            buffer = []
            while (
                i < len(lines) - 1
                and not lines[i].endswith(")")
                and lines[i + 1] != "AIS"
            ):
                i += 1
            i += 1
            continue
        if not active or line == "END OF PIB":
            i += 1
            continue
        if not buffer and line in ("AIS", "no NOTAM available"):
            i += 1
            continue
        notam = re.match(r"^NOTAM ([A-Z]{2}):([A-Z]\d+/\d{4})", line)
        if not notam:
            buffer.append(line)
            i += 1
            continue

        item = {"n": notam.group(2), "s": notam.group(1)}
        if aerodrome is not None:
            item["a"] = aerodrome
        if fir is not None:
            item["f"] = fir
        text_lines: list[str] = []
        schedule = False
        for buffered in buffer:
            match = re.match(r"^FROM: (.{17}) TO: (.*)$", buffered)
            if match:
                item["b"] = pt(match.group(1))
                item["e"] = 0 if re.match(r"^PERM", match.group(2)) else pt(match.group(2))
                if match.group(2).endswith("EST"):
                    item["est"] = 1
                schedule = False
                continue
            match = re.match(r"^LOWER: (.*)$", buffered)
            if match:
                item["lo"] = match.group(1)
                schedule = False
                continue
            match = re.match(r"^UPPER: (.*)$", buffered)
            if match:
                item["up"] = match.group(1)
                schedule = False
                continue
            match = re.match(r"^SCHEDULE: (.*)$", buffered)
            if match:
                item["sc"] = match.group(1)
                schedule = True
            elif schedule:
                item["sc"] += " " + buffered
            else:
                text_lines.append(buffered)
        if text_lines:
            match = re.match(r"^\+?\s*A\) ([A-Z]{4}(?: [A-Z]{4})*)$", text_lines[0])
            if match:
                airports = match.group(1).split(" ")
                item["a"] = airports[0]
                item["al"] = airports
                text_lines = text_lines[1:]
        item["x"] = "\n".join(text_lines)
        if not item["x"].startswith("See aerodrome "):
            items.append(item)
        buffer = []
        i += 1
    return items


def issued_time(text: str) -> int:
    match = re.search(r"(\d\d) ([A-Z]{3}) (\d{4}) (\d\d):(\d\d) UTC", text)
    if not match:
        return int(time.time() * 1000)
    day, month, year, hour, minute = match.groups()
    return pt(f"{day} {month} {year} {hour}:{minute}")


def main() -> None:
    if len(sys.argv) not in (2, 3):
        raise SystemExit("usage: fetch_pib_index.py INDEX_OUTPUT [PARSED_OUTPUT]")
    index_output = Path(sys.argv[1])
    parsed_output = Path(sys.argv[2]) if len(sys.argv) == 3 else index_output.with_name("notam.json")

    with open_with_retries(API, "application/json", 30) as response:
        if response.status != 200:
            raise RuntimeError(f"PIB index returned HTTP {response.status}")
        payload = json.load(response)
    data = payload.get("data") if isinstance(payload, dict) else None
    if not isinstance(data, list):
        raise RuntimeError("PIB index response has no data array")

    selected = choose_bulletins(data)
    parsed: dict[str, dict] = {}
    for kind, entry in zip(("sa", "intl"), selected):
        name = pdf_name(entry)
        pdf, url = download_pdf(entry)
        text = extract_pdf_text(pdf, name)
        items = parse_pib(text)
        # Never replace a good snapshot with an empty result caused by a parser
        # or text-extraction failure.  A genuinely empty bulletin is allowed
        # only when SANS explicitly says that no NOTAM is available.
        if not items and "no NOTAM available" not in text:
            raise RuntimeError(f"No NOTAM records could be parsed from {name}")
        parsed[kind] = {"t": issued_time(text), "it": items, "valid": True}
        print(f"{kind}: {name}; {len(items)} NOTAM; reachable: {url}")

    # Write both outputs only after both PDFs have been downloaded and parsed.
    # A failed run therefore leaves the previous static files untouched.
    index_tmp = index_output.with_name(index_output.name + ".tmp")
    parsed_tmp = parsed_output.with_name(parsed_output.name + ".tmp")
    try:
        index_output.parent.mkdir(parents=True, exist_ok=True)
        parsed_output.parent.mkdir(parents=True, exist_ok=True)
        index_tmp.write_text(
            json.dumps({"data": list(selected)}, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        parsed_tmp.write_text(
            json.dumps(parsed, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        index_tmp.replace(index_output)
        parsed_tmp.replace(parsed_output)
    finally:
        for temporary in (index_tmp, parsed_tmp):
            if temporary.exists():
                temporary.unlink()
    print(f"wrote {index_output}")
    print(f"wrote {parsed_output}")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:
        print(f"NOTAM update failed: {error}", file=sys.stderr)
        sys.exit(1)

    
