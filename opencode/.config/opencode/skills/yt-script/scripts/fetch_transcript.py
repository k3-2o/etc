#!/usr/bin/env python3
"""Fetch a YouTube transcript through the innertube player API and timedtext."""

import argparse
import html
import json
import re
import subprocess
import sys

# DoH keeps DNS resolution off the local resolver, which may be tampered with.
DOH_URL = "https://cloudflare-dns.com/dns-query"
PLAYER_URL = "https://www.youtube.com/youtubei/v1/player?prettyPrint=false"
# The ANDROID client works logged out and avoids the consent wall.
ANDROID_UA = "com.google.android.youtube/20.09.39 (Linux; U; Android 14) gzip"
BROWSER_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
)
VIDEO_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")


def fail(message):
    print("ERROR: " + message, file=sys.stderr)
    raise SystemExit(1)


def run_curl(args, timeout=30):
    command = ["curl", "-sS", "--max-time", "20", "--doh-url", DOH_URL] + args
    try:
        result = subprocess.run(
            command,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
    except FileNotFoundError:
        fail("curl not found; install curl 7.62 or newer")
    except subprocess.TimeoutExpired:
        fail("curl timed out after 20 seconds")
    if result.returncode != 0:
        detail = result.stderr.strip() or "curl exited with code " + str(result.returncode)
        if "doh-url" in detail.lower():
            fail("curl is too old for --doh-url; install curl 7.62 or newer")
        fail("network request failed: " + detail)
    return result.stdout


def fetch_player(video_id, lang):
    body = json.dumps(
        {
            "context": {
                "client": {
                    "clientName": "ANDROID",
                    "clientVersion": "20.09.39",
                    "androidSdkVersion": 34,
                    "hl": lang or "en",
                }
            },
            "videoId": video_id,
        },
        separators=(",", ":"),
    )
    raw = run_curl(
        [
            "-A",
            ANDROID_UA,
            "-X",
            "POST",
            PLAYER_URL,
            "-H",
            "Content-Type: application/json",
            "-d",
            body,
        ]
    )
    try:
        return json.loads(raw)
    except ValueError:
        fail("YouTube returned an unexpected player response; the video may be unavailable")


def caption_tracks(player):
    captions = player.get("captions") or {}
    renderer = captions.get("playerCaptionsTracklistRenderer") or {}
    return renderer.get("captionTracks") or []


def prefer_manual(tracks):
    return sorted(tracks, key=lambda track: (track.get("kind") or "").lower() == "asr")[0]


def choose_track(tracks, lang):
    if lang:
        matches = [track for track in tracks if track.get("languageCode") == lang]
        if not matches:
            matches = [
                track
                for track in tracks
                if (track.get("languageCode") or "").lower() == lang.lower()
            ]
        if not matches:
            prefix = lang.lower() + "-"
            matches = [
                track
                for track in tracks
                if (track.get("languageCode") or "").lower().startswith(prefix)
            ]
        if not matches:
            fail("no '" + lang + "' track; run with --list to see available languages")
        return prefer_manual(matches)

    first = tracks[0]
    code = (first.get("languageCode") or "").lower()
    same_language = [
        track
        for track in tracks
        if (track.get("languageCode") or "").lower() == code
    ]
    return prefer_manual(same_language)


def with_json3(url):
    if re.search(r"[?&]fmt=", url):
        return re.sub(r"([?&])fmt=[^&]*", r"\1fmt=json3", url, count=1)
    separator = "&" if "?" in url else "?"
    return url + separator + "fmt=json3"


def clean_text(text):
    lines = [" ".join(line.split()) for line in text.splitlines()]
    return "\n".join(line for line in lines if line)


def parse_xml(raw):
    text = raw.replace("</p>", "\n").replace("</text>", "\n")
    text = re.sub(r"<[^>]+>", " ", text)
    return clean_text(html.unescape(text))


def fetch_caption_text(base_url):
    raw = run_curl(["-A", BROWSER_UA, with_json3(base_url)])
    if not raw.strip():
        fail("caption download was empty; the track may be unavailable")
    try:
        data = json.loads(raw)
    except ValueError:
        text = parse_xml(raw)
    else:
        chunks = []
        for event in data.get("events") or []:
            segment = "".join(
                part.get("utf8", "") for part in event.get("segs") or []
            )
            cleaned = clean_text(segment)
            if cleaned:
                chunks.append(cleaned)
        text = "\n".join(chunks)
    if not text:
        fail("caption track contained no text")
    return text


def parse_args(argv):
    parser = argparse.ArgumentParser(
        description="Fetch a YouTube transcript.",
        usage="%(prog)s [--list] VIDEO_ID [lang]",
    )
    parser.add_argument(
        "--list",
        action="store_true",
        help="list available caption tracks and exit",
    )
    parser.add_argument("video_id", help="11-character YouTube video ID")
    parser.add_argument(
        "lang",
        nargs="?",
        default="",
        help="caption language code, e.g. en or de-DE",
    )
    return parser.parse_args(argv)


def main(argv=None):
    args = parse_args(argv)
    video_id = args.video_id.strip()
    if not VIDEO_ID_RE.fullmatch(video_id):
        fail(
            "invalid video ID '"
            + args.video_id
            + "'; pass the 11-character ID, not the full URL"
        )

    player = fetch_player(video_id, args.lang)
    tracks = caption_tracks(player)
    if not tracks:
        reason = (player.get("playabilityStatus") or {}).get("reason")
        if reason:
            fail("no captions: " + reason)
        fail("no captions; the video has none, is private or deleted, or is region-blocked")

    if args.list:
        for track in tracks:
            code = track.get("languageCode") or "?"
            kind = track.get("kind") or "manual"
            print(code + "  kind=" + kind)
        return 0

    track = choose_track(tracks, args.lang)
    base_url = track.get("baseUrl")
    if not base_url:
        fail("the selected caption track has no URL")
    text = fetch_caption_text(base_url)
    sys.stdout.write(text + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
