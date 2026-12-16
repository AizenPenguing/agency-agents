# Egg Heist: Background Music (DMCA-safe)

Researched 2026-12-16. Sources are listed inline. Where a fact comes only from a DevForum
post or a third-party blog, it is marked **(community)** or **(secondary)**, so you can check it
before relying on it.

---

## 1. What is safe on Roblox right now, and why

**The short version:** only play music that (a) comes from Roblox's own licensed library in
the Creator Store, or (b) you uploaded yourself and have a license for. Anything else can be
muted or deleted, and repeated copyright strikes can hit the account.

### Audio privacy (the 2022 change)
- Since March 2022, newly uploaded audio is **private by default**, and existing audio longer
  than 6 s was made private. Roblox's licensed music and SFX catalog stayed **public** and
  usable in any experience.
  Source: https://devforum.roblox.com/t/action-needed-upcoming-changes-to-asset-privacy-for-audio/1701697
  and https://devforum.roblox.com/t/update-changes-to-asset-privacy-for-audio/1715717
- So a random audio id from someone else will usually play as **silence** in your game,
  because it is private to its owner. Audio you upload plays in experiences owned by the
  same owner. If Egg Heist is group-owned, upload the audio **to the group**. You can grant
  other experiences access from the asset's Configure page **(community)**.

### Safe option A: Roblox's licensed music library (free)
- Roblox licenses music from APM, Monstercat, and newer partners, and you can use it for
  free inside Roblox experiences. Roblox's help page: you may use **up to 250 licensed
  tracks at a time** in one game, boomboxes included, and you can change them with Studio
  sound properties (pitch, effects).
  Source: https://en.help.roblox.com/hc/articles/360000927163
- Monstercat partnership ("free in your games"): https://devforum.roblox.com/t/roblox-monstercat-3/688452
- Music uploaded by artists through DistroKid appears in the Creator Store Audio tab. You
  must "acquire" it into your inventory first. Inserting it in Studio does this
  automatically. **Groups currently cannot acquire Creator Store audio**, so a group-owned
  game may not be able to use DistroKid tracks **(community)**.
  Source: https://devforum.roblox.com/t/amplify-your-experiences-with-new-music/3164792
- **New this month:** Epidemic Sound tracks started arriving in the Creator Store on about
  2 Dec 2026. They are licensed for use **on Roblox only**. Their "free" status was still
  being finalized in Roblox's FAQ **(secondary)**.
  Sources: https://gamesbeat.com/roblox-teams-up-with-epidemic-sound-to-bring-licensed-music-to-games-and-gameplay-clips/ ,
  https://www.musicbusinessworldwide.com/roblox-partners-with-epidemic-sound-to-bring-royalty-free-music-to-games-and-on-platform-creator-content/
- Licensed tracks are for use **on Roblox only**. Don't download them for trailers or
  YouTube, and don't build an in-game "music player/streaming library".

### Safe option B: your own uploads with a real license
- You may import audio only if you hold the legal rights to it. Current allowance:
  **ID-verified accounts get 2,000 free audio imports per 30 days, and unverified accounts
  get 100.** Older DevForum posts quote 10/100 per month; those numbers are out of date.
  Source: https://create.roblox.com/docs/audio/assets
- Uploads go through automated moderation, including IP/fingerprint matching. Developers
  report that legitimately licensed tracks are sometimes taken down, with no easy appeal
  **(community)**.
  Sources: https://devforum.roblox.com/t/licensed-audio-removed-despite-proof-and-permission-%E2%80%93-no-way-to-restore/3631363 ,
  https://devforum.roblox.com/t/sound-repeatedly-taken-down-for-false-ip-violations/3309862
  For each upload, keep a copy of the license page, the download, and the date in a private
  folder. That record is your proof if anything is challenged.

### What to avoid
- **"Bypassed" audio ids** and "music code" lists from YouTube or TikTok. They are uploads
  of copyrighted songs disguised to get past the filter. They get deleted, the sound goes
  silent, and the uploader (and sometimes the game) can be moderated.
- **Popular songs** and **YouTube/Spotify rips**, even short clips. Owning a song on
  Spotify, or "giving credit", is not a license.
- "No copyright" YouTube channels with no written license. The license page is what counts.

### How takedowns work
- Roblox processes DMCA takedown requests and runs **Rights Manager**, where rights holders
  report infringing audio. A removed asset plays as silence.
  Source: https://devforum.roblox.com/t/amplify-your-experiences-with-new-music/3164792
- **YouTube Content ID** is a separate system. It only matters if you or players post
  gameplay videos. Some royalty-free tracks are registered with Content ID by their authors.
  A claim is not a strike, and you usually clear it by showing the license. Pixabay marks
  these tracks with a shield icon, so skip those tracks.
  Source: https://pixabay.com/en/service/faq/

---

## 2. Step by step

### A. Use a track from the Roblox licensed library
1. In Studio, open **View → Toolbox → Creator Store**, choose **Audio** in the category
   dropdown, or browse https://create.roblox.com/store/audio.
2. Filter **Audio Type = Music**. Set a duration filter: loopable 1–3 min tracks work best.
3. Search mood words (see the list in section 3). Prefer tracks whose creator is
   **Roblox**: the APM/Monstercat/partner catalog. Epidemic Sound has its own
   "New Epidemic Sound Music" shelf under Discover.
4. Preview the track. Check that it loops cleanly and isn't too busy under SFX.
5. Right-click the track → **Copy Asset ID**, or take the number from its store URL.
6. Paste it into `src/shared/Config.luau`:
   ```lua
   Config.Music = {
       Volume = 0.3,
       Playlist = {
           { id = 1234567890, name = "Track Title" }, -- placeholder: replace with the real id
       },
       InvasionTrack = { id = 1234567890, name = "Track Title" },
   }
   ```
7. Playtest in Studio **and** in a live server. If a track is silent, it is private or
   was removed, so pick another one.

### B. Upload your own (royalty-free / CC0) track
1. Download the track from its official page (links below) and save the license page
   (PDF or screenshot) next to it.
2. Convert it to **.ogg or .mp3**, trim the silence at the start so it loops, and
   normalize to about -14 LUFS so tracks have the same loudness.
3. Upload it with **Creator Dashboard → Development Items → Audio**, or Studio **Asset
   Manager → Import**. If the game is group-owned, upload it as the group. Free within the
   monthly limits above.
4. Wait for moderation (usually minutes). Copy the asset id into `Config.Music.Playlist`.
5. If the license requires credit (CC BY), add the credit text to **both** the game
   description and an in-game Credits panel.

---

## 3. Curated shortlist

### 3a. Licensed Roblox library (search recipes; no ids verified)
I could not find any source page that states a specific Roblox-library asset id for these
moods, so **no ids are listed here. Don't trust ids from random lists.** In the Creator
Store (Audio → Music, creator "Roblox"), search:

| Use | Search terms |
|---|---|
| Main loop (playful) | `quirky`, `playful`, `cartoon`, `bouncy`, `happy ukulele` |
| Main loop (chiptune) | `chiptune`, `8-bit`, `retro game`, `arcade` |
| Sneaky heist vibe | `caper`, `sneaky`, `pizzicato`, `spy comedy` |
| Invasion (energetic) | `chase`, `action comedy`, `upbeat electronic`, `arcade boss` |

Write the ids you choose into the table in section 4.

### 3b. Royalty-free / CC0 tracks to upload yourself

| # | Title | Artist | Fit | License | Source |
|---|---|---|---|---|---|
| 1 | My Street | congusbongus | Main: upbeat 8-bit "happy starting town" | **CC0** (no credit needed) | https://opengameart.org/content/my-street |
| 2 | Happy Adventure (Loop) | TinyWorlds | Main: happy, fun chiptune loop | **CC0** | https://opengameart.org/content/happy-adventure-loop |
| 3 | The Arplands | LordZintick | Main: upbeat, loopable chiptune | **CC0** (credit requested, not required) | https://opengameart.org/content/the-arplands |
| 4 | 8 bit concentration loop | cosmac | Main/lobby: light upbeat loop | **CC0** | https://opengameart.org/content/8-bit-concentration-loop |
| 5 | Shine Blitz | zesona | **Invasion**: driving, 140 BPM, loopable | **CC0** | https://opengameart.org/content/shine-blitz |
| 6 | Sunshine Skirmish (loop) | Trevor Lentz | **Invasion**: bright battle energy | **CC BY 4.0** | https://opengameart.org/content/sunshine-skirmish-loop |
| 7 | Nintendo Style – Upbeat Music Loop 05 | PlayOnLoop | Main: classic platformer feel | **CC BY** (see page for version) | https://opengameart.org/content/nintendo-style-upbeat-music-loop-05 |
| 8 | Sneaky Snitch | Kevin MacLeod | Main: playful "sneaking" heist | **CC BY 4.0** | https://incompetech.com (search title) |
| 9 | Investigations | Kevin MacLeod | Main: comedic snooping | CC BY 4.0 **(secondary; confirm on page)** | https://incompetech.com (search title) |
| 10 | Monkeys Spinning Monkeys | Kevin MacLeod | Main/lobby: goofy, bouncy | **CC BY 4.0** | https://incompetech.com (search title) |
| 11 | Fluffing a Duck | Kevin MacLeod | Main: silly, light | **CC BY 4.0** | https://incompetech.com (search title) |

**Required attribution text:**
- Kevin MacLeod (Incompetech FAQ: https://incompetech.com/music/royalty-free/faq.html):
  `"Sneaky Snitch" Kevin MacLeod (incompetech.com) Licensed under Creative Commons: By Attribution 4.0 License http://creativecommons.org/licenses/by/4.0/`
  Use one line per track, with the title changed.
- Trevor Lentz: `"Sunshine Skirmish" by Trevor Lentz (opengameart.org), CC BY 4.0`
- PlayOnLoop: `"Nintendo Style – Upbeat Music Loop 05" by PlayOnLoop.com, CC BY`
- CC0 tracks: no credit required. A thank-you in the credits is still nice.

**Caveats:**
- *Monkeys Spinning Monkeys* and *Fluffing a Duck* are extremely widely used (TikTok, the
  Golden Globes). That makes them **more likely to trip automated IP matching** on upload,
  and they sound "meme-y". This risk is my inference and not verified. Prefer #1–5 and #8
  first.
- Some sites re-host Kevin MacLeod tracks under other terms (filmmusic.io standard
  license). Download from incompetech.com itself.
- **Pixabay Music** and **FreePD** (CC0, https://freepd.com) are good places to browse
  further. On Pixabay, avoid tracks with the Content ID shield. I didn't verify individual
  upbeat titles there, so none are listed above.

---

## 4. Recommended setup

**Main playlist (shuffle, 4 tracks):**
1. My Street (CC0)
2. Happy Adventure (Loop) (CC0)
3. Sneaky Snitch (CC BY, credit)
4. The Arplands (CC0)

Optionally swap one or two for Roblox-library finds:

| Slot | Title | Asset id | Source (Roblox / upload) |
|---|---|---|---|
| Main 5 | | | |
| Invasion alt | | | |

**Invasion track:** Shine Blitz (CC0). Use Sunshine Skirmish (CC BY) as the alternate.

**Playback notes:**
- `Config.Music.Volume = 0.3` (already set). Keep music below the SFX so egg pickups,
  alarms, and invasion cues are clear. Put music in its own `SoundGroup` ("Music") so a
  single knob controls it.
- **Crossfade** about 1.5–2 s when switching tracks or entering or leaving an invasion.
  Tween the outgoing `Volume` → 0 while the incoming track goes 0 → 0.3. Resume the main
  playlist where it left off after the invasion ends, or move to the next track.
- Set `Looped = true` for the invasion track. For the playlist, use `Looped = false` and
  advance to the next track on `Ended`. Shuffle, but don't repeat the same track twice in a
  row.
- Play music **client-side** from a LocalScript, so each player's mute applies only to them.
- **Mute toggle** (the UI designer is adding the button): toggle `SoundGroup.Volume` between
  0 and 0.3. Save the choice per player (attribute or DataStore setting) so it persists.
  Default is on.
- Keep a `CREDITS` list in the game description and an in-game Credits panel for every
  CC BY track. Keep the license screenshots in a private folder, not in the repo, if it is
  public.
