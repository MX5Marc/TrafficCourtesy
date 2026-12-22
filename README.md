# Traffic Courtesy 1.0.0.0

[Illustrated player guide](docs/Traffic-Courtesy-Player-Guide.pdf) · [Derwen Modding downloads](https://github.com/MX5Marc/Derwen-Modding-Downloads/releases)

**Mod for Farming Simulator** · FS25 · PC · Single-player

Meet an oncoming car on a narrow lane and the driver will slow down, pull over to their left and move back once you and your trailer are clear. Traffic Courtesy works on roads where both directions share one traffic route. A road can look narrow but still use separate routes in the map.

### Ask for room

When an oncoming vehicle is within 25 m on the same route, tap the horn twice in quick succession or hold it for 1.5 seconds. Leave enough space for the back of your trailer to pass.

### Record collisions

Accident recording starts **Off**. In **Game Settings**, try **Minimum Accident Speed** at **5 km/h** (about 3 mph). Choose **2 km/h** to pick up slower knocks. If a roadside object keeps triggering false reports, use **Manage collision exclusions** to ignore it for that save.

Three other mods can use recorded impacts. Each is optional.

- **Welsh Fencing & Stone Walls** (`FS25_DM_WelshFencing.zip`) can show damage where you hit a boundary on your land. A single strike across adjoining sections produces one report. Stone walls and timber fences are identified separately.
- **Advanced Damage System** can apply component damage to compatible vehicles.
- **Realistic Farm Administration** can record incidents for insurance. Your policy determines cover.

### Install

Download **`FS25_DM_TrafficCourtesy.zip`** from **Assets**. Keep it zipped in `Documents/My Games/FarmingSimulator2025/mods`, replacing any older copy. Select **Traffic Courtesy** when you load your save.

The illustrated **`Traffic-Courtesy-Player-Guide.pdf`** is a separate download. You only need the mod ZIP in your mods folder.

### Use and sharing

You can play, make private edits and share gameplay videos. Multiplayer use is welcome where supported. Please share the official download link. Get written permission before redistributing files, publishing edits, bundling the mod with a map or reusing scripts or assets. Third-party rights remain in place.

Read the [Derwen Modding Licence v1.0](LICENSE.txt) or see the end of `modDesc.xml` in the ZIP.

## Source and packaging

The game files start at `modDesc.xml` in this directory. The archive rules exclude documentation, repository files and tests. To export the checked-out commit for local use, run the following from the repository root.

```sh
git archive --format=zip -o ../FS25_DM_TrafficCourtesy.zip HEAD
```

The release ZIP uses fixed timestamps and compression. A Git export can have a different archive checksum even when all 5 game files match.

| Download | SHA-256 |
| --- | --- |
| `FS25_DM_TrafficCourtesy.zip` | `b14019b57dd109f3b5a48e0815d85b88dd2341da03cf3173c9857706014e6b33` |
| `Traffic-Courtesy-Player-Guide.pdf` | `093011ecb7f4dbbf07e5b41ca2adc713c02d7516e1c31c9b740eb53d6d36e1fc` |

See [incident behaviour and offline tests](README_TrafficIncidents.txt) for the optional damage and insurance integrations.
