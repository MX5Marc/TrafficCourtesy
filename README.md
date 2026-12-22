# Traffic Courtesy 1.0.0.0

[Illustrated player guide](docs/Traffic-Courtesy-Player-Guide.pdf) · [Derwen Modding downloads](https://github.com/MX5Marc/Derwen-Modding-Downloads/releases)

**Farming Simulator 25 · PC · Single-player**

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

*Derwen Modding*

## Source and packaging

The game files start at `modDesc.xml` in this directory. The archive rules exclude documentation, repository files and tests. To export the checked-out commit for local use, run the following from the repository root.

```sh
git archive --format=zip -o ../FS25_DM_TrafficCourtesy.zip HEAD
```

The release ZIP uses fixed timestamps and compression. A Git export can have a different archive checksum even when all 5 game files match.

| Download | SHA-256 |
| --- | --- |
| `FS25_DM_TrafficCourtesy.zip` | `82c97150c80ce54b2bd340c39acdc8ed5f5fca21b4eacac3ec4fa0184446c460` |
| `Traffic-Courtesy-Player-Guide.pdf` | `2c697328a08642b116b4088218ae890e8d7eb0da1c4af592d2d3dcb56fbb289c` |

See [incident behaviour and offline tests](README_TrafficIncidents.txt) for the optional damage and insurance integrations.
