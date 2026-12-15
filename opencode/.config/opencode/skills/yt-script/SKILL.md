---
name: yt-script
description: "Fetch YouTube video transcripts. Use when provided a (youtube.com, youtu.be) link"
compatibility: "curl 7.62+, Python 3.8+."
---

## Workflow

### Step 1: Extract the Video ID

Parse the user's YouTube URL to get the 11-character video ID.

| URL format | Extract |
|---|---|
| `https://youtu.be/VIDEO_ID` | `VIDEO_ID` (after `youtu.be/`, before any `?`) |
| `https://www.youtube.com/watch?v=VIDEO_ID` | `VIDEO_ID` (value of `v` parameter) |
| `https://www.youtube.com/embed/VIDEO_ID` | `VIDEO_ID` (after `/embed/`) |

Strip any trailing query parameters (`?si=...`, `&t=...`, etc.) from the ID.

### Step 2: Run the script

Script: `scripts/fetch_transcript.py`, relative to this skill's directory. Run it with `python3`, never with a shell interpreter. Pass the video ID as the argument. Print the entire transcript to stdout; do not trim it.

```sh
python3 scripts/fetch_transcript.py VIDEO_ID
```

**Notes:**

- Returns the video's default caption language, preferring a manual track over auto-generated. Pass a language code to choose another.
- No setup needed. Errors go to stderr with an `ERROR:` prefix.
- `python3 scripts/fetch_transcript.py --help` prints usage.

#### If it fails

| Symptom | What to do |
|---|---|
| `ERROR: no captions` or `ERROR: caption download was empty` | The video has no captions, is private/deleted, or is region-blocked. Say so. |
| `ERROR: invalid video ID` | Re-read the URL and pass only the 11-character ID. |
| `ERROR: no 'xx' track` | Run `--list` and pass one of the language codes it prints. |
| `ERROR: network request failed` | Network is down at a fundamental level; tell the user. |
| `ERROR: curl not found` or `curl is too old` | Install curl 7.62+ or use a machine that has it. |
| Everything above fails | As a last resort only: if web tools are available, summarize via a web search / web-fetch of a transcript-summary site and note it's a third-party summary, not the video's transcript. Otherwise report it couldn't be fetched. |

Languages: `python3 scripts/fetch_transcript.py VIDEO_ID en` fetches a specific language; `python3 scripts/fetch_transcript.py --list VIDEO_ID` prints what's available first.

### Step 3: Read and Summarize

Read through the full transcript and provide a summary covering:

1. **What the video is about**: main topic/thesis
2. **Key points or arguments** the creator makes
3. **Conclusion or call to action** (if any)
4. **Any notable examples or stories** used
