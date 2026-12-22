Traffic Courtesy 1.0.0.0 - collision incidents and ADS integration

1.0.0.0 recognises the stone sections in Welsh Fencing & Stone Walls as
walls. A single strike across joined panels or posts produces one accident
record and one vehicle damage assessment. The collision report retains the
selected physical part for the fencing and insurance mods. After pulling
clear, a later strike can cause fresh damage. Existing incident history
is unchanged. Welsh Fencing remains optional.

The scanner recognises the original FS25_WelshFencing catalogue and the
FS25_DM_WelshFencing release under objects/fences/. Only enable one Welsh
package per save. A different owning mod takes precedence over a similar path.

0.1.7.20 caches the discovered TrafficSystemVehicles roots for two seconds and
their direct vehicle nodes for 750 ms. Courtesy and 100 ms incident scans still
read current world positions, but no longer enumerate the entire scene root,
rebuild traffic-node tables or inspect collision flags on every scan. This
retains multi-root support while reducing the per-frame script cost it added.

0.1.7.19 expands Deutschland-specific static exclusions after a full I3D audit.
Clearly named asphalt, road, paving and kerb meshes are ignored, together with
exact model/node pairs using confirmed drain/grating and port-trim edge meshes.
Rules require the Deutschland hierarchy and leave walls, fences, barriers,
buildings, street furniture and similarly named objects on other maps active.

0.1.7.18 excludes the driveable dealership kerb collision named Altro.008 only
when it belongs to Deutschland's Zona_Indu_Nuova model hierarchy. The map marks
that port-trim mesh with the building collision group, which previously created
false building incidents and RFF claims when a vehicle crossed the kerb.

0.1.7.17 discovers every top-level TrafficSystemVehicles root. Maps such as
Trefor and Traffic Density Control can create several same-named sibling roots,
one per traffic system; the previous build inspected only the first one. Direct
children are treated as live native traffic vehicles, matching Trefor's own
traffic scripts, while recursive flagged-root discovery remains available for
maps that add another grouping level.

0.1.7.16 discovers traffic vehicles recursively beneath the global
TrafficSystemVehicles container rather than assuming every live vehicle is a
direct child. A rigid node carrying the TRAFFIC_VEHICLE collision flag is
treated as the vehicle root and its descendants are not scanned again. This
supports maps such as Trefor that group traffic from several traffic systems in
nested containers. Incident normalisation uses the same flagged-root rule.

0.1.7.15 adds focused horn diagnostics. drTCHornDebug toggles gesture and request
logging; drTCHornScan writes the local horn state plus every traffic root within
60 m, including spline projection, road distance, alignment, travel direction
and the exact acceptance or rejection reason. Controlled-vehicle lookup now has
mission-player and legacy fallbacks, and horn-hook installation retries after
map load if the Honk specialization was not ready initially.

0.1.7.14 adds a horn-request fallback for a close face-to-face encounter. Two
quick horn taps within 650 ms or a continuous 1.5 second horn can force the
nearest opposite-direction traffic vehicle on the player's current spline to
begin a courtesy manoeuvre within 25 m. This bypasses movement confirmation for
stationary stand-offs while retaining strict spline, alignment and direction
checks. Normal horn sound remains unchanged and convoy followers still join.

0.1.7.13 improves oncoming traffic recognition around bends. A direct opposing
vehicle heading still permits an immediate straight-road response. When the
vehicles do not yet face each other, opposite travel directions on the same
spline plus measured decreasing road distance across scans confirms the
approach. The strict spline projection and local alignment checks remain in
place to exclude side-road traffic at junctions.

0.1.7.12 extends a courtesy encounter to a same-direction traffic queue. Cars
behind the lead vehicle join when each successive gap is no more than 20 m and
their heading aligns with the car ahead. Up to eight followers share the lead
vehicle's pull-in and release offset, including temporary collision suppression
where required. Existing spline and heading filters continue to reject side
roads and crossing traffic.

0.1.7.11 uses a fallback for native traffic collision volumes that cannot be
offset through Lua. Standard traffic keeps the proven visual-child pull-over,
while its rigid root collision mask is temporarily disabled for the courtesy
encounter and restored exactly as the vehicle returns. Incident detection also
ignores that deliberately suppressed centred volume during the encounter.

0.1.7.10 includes the traffic vehicle root itself in collision discovery. On
Trefor and standard GIANTS assets, that root is the rigid TRAFFIC_VEHICLE shape
and the visible model is nested beneath it. The previous build inspected only
children, so it did not activate traffic-root movement for those vehicles.

0.1.7.9 moves the complete traffic vehicle root for standard GIANTS traffic
assets. Their orange debug collision volume is generated and owned internally
by the traffic system, so moving the collisionGeometry child alone does not move
the live volume. Root movement carries the visual vehicle and native collision
volume together; custom collision-named assets retain the child-offset path.

0.1.7.8 moves standard GIANTS traffic collision bodies with the visible car.
Collision discovery now recognises direct rigid-body children carrying the
TRAFFIC_VEHICLE collision flag as well as custom collision-named nodes. The
collision offset is reapplied each frame because the native traffic system can
restore its kinematic collision body while driving. This fixes maps such as
Trefor where collisionGeometry points at a model-named root child.

0.1.7.7 resolves generic map collision child names to useful incident targets.
Tree collision nodes such as LOD0/LOD1 are reported as Tree, and collision nodes
under a telegraph-pole hierarchy are reported as Telegraph Pole and classified
as street furniture. Both remain valid collisions for damage and insurance.

0.1.7.6 excludes static collision nodes whose name or ten-level parent
hierarchy contains footpath, sidewalk or pathway. This removes BallySpring's
footpath02Vis ground-surface incidents without excluding hedge, wall, fence or
building impacts. Pedestrian checks now inset the vehicle-reported footprint by
0.75 m front/rear and 0.20 m at each side, reducing premature notifications from
vehicle bounds that extend beyond the visible body. The 100 ms performance
sampling interval remains unchanged.

0.1.7.5 records the exact collision node name, node ID, full I3D path, parent
hierarchy, collision filter, mapped object name and mapped object class for each
accepted incident. The OBJECT log line is intended to identify map-specific
false positives such as BallySpring LOD and hedge collision shapes. Run
drTCObjects to reprint details for up to 20 recent persisted incidents.

0.1.7.4 prevents side-road traffic at junctions from inheriting courtesy pull-in
and slow-down behaviour. A candidate must now be aligned with the player's road
spline and its actual vehicle heading must face substantially against the
player's heading. Perpendicular and crossing traffic is rejected before a
courtesy encounter begins.

0.1.7.3 reduces steady script cost. Collision sampling runs at 10 Hz instead of
20 Hz; active pedestrian cache refresh runs once per second; courtesy look-ahead
runs every 450 ms; and active encounter distance/route/collision verification
uses slightly longer safe intervals. Pedestrians are first obtained directly
from GIANTS' pedestrian system, avoiding the expensive whole-scene discovery
scan when those runtime nodes are available. The proven fallback remains for
maps whose pedestrian system does not expose active nodes.

0.1.7.2 makes crash consequences materially stronger. Guaranteed base ADS
condition loss is now 0.5% MINOR, 2% MODERATE, 6% SERIOUS and 15% SEVERE before
zone and mass weighting; ADS adds its configured stress multiplier. Breakdown
rolls are now 10% MINOR, 45% MODERATE, 85% plus a second 35% roll for SERIOUS,
and two guaranteed zone-appropriate stage-2 outcomes for SEVERE. A selected
breakdown already present on the vehicle is advanced instead of silently
blocking the crash outcome. Multiple outcomes and their stages are exposed and
persisted for RFF through adsSourceBreakdowns/adsTargetBreakdowns.

0.1.7.1 exposes DerwenTrafficIncidents API_VERSION=1 for insurance consumers.
registerIncidentListener(owner, callback) receives each completed new incident;
getLatestIncident() and getIncidentHistory() provide pull access. ADS collision
records now include exact per-system condition and stress deltas for both sides,
plus the ID and starting stage of any crash-created breakdown. These values are
also persisted in trafficCourtesy.xml for later RFF claim handling.

0.1.7.0 increases crash-created ADS breakdown chances to 5% MINOR, 25%
MODERATE, 60% SERIOUS and 90% SEVERE. It also detects impacts by the controlled
tractor, trailer or implement against streamed pedestrians. Pedestrians use the
same minimum accident speed, severity bands, contact guard, incident history and
notification path. They are recorded as PEDESTRIAN targets. No ragdoll, charge
or direct ADS mechanical failure is applied for pedestrian impacts.

0.1.6.2 restricts crash-created ADS breakdowns to physical-impact outcomes.
Front: coolant leak, fan clutch failure or steering linkage damage.
Rear: hydraulic cylinder leak, PTO clutch slip or fuel-line air leak.
Side: wheel-bearing damage, steering linkage damage, brake malfunction or a
hydraulic cylinder leak. Vehicle applicability is checked before selection.
Gradual wear and reliability failures such as corroded wiring, sulphated
batteries, clogged filters, engine internals, transmission wear and harvest
processing wear are excluded from collision rolls. Guaranteed system condition
damage now follows the same model: front affects chassis/cooling, rear affects
chassis/hydraulics/fuel, and side impacts affect chassis.

0.1.6.1 adds a separate chance that an accepted crash immediately creates one
of ADS's own applicable breakdowns in an affected system: 2% for MINOR, 12% for
MODERATE, 35% for SERIOUS and 70% for SEVERE. ADS chooses the actual breakdown,
so vehicle applicability and existing issues remain under ADS control. Severe
crash breakdowns begin at stage 2; other crash breakdowns begin at stage 1.
The guaranteed condition and stress loss from 0.1.6.0 remains unchanged.

0.1.6.0 applies collision wear through the vehicle functions exposed by
Advanced Damage System 0.9.2.6. Chassis condition is affected in every accepted
impact. Front impacts can also affect cooling; rear and side impacts can also
affect transmission condition. The existing MINOR, MODERATE, SERIOUS and SEVERE
speed bands set the base amount, with a limited mass-ratio adjustment when both
vehicle masses are known. ADS receives damage only on vehicles where its
specialization is active and enabled. Traffic Courtesy continues normally when
ADS is absent, an object has no ADS support, or that vehicle is excluded in ADS.
ADS remains responsible for resulting effects, repairs, saving and network sync.

0.1.5.0 adds BUILDING, FENCE, GATE, WALL, TREE, STREET_FURNITURE and
OTHER_STATIC incidents. Placeable ownership and filenames are recorded when
GIANTS maps the collision node to an object; otherwise farmland is retained as
location context and ownership remains unresolved. No object damage is applied.
Map-static classification partly depends on descriptive node names.
Vehicle incidents use signed closing speed. Because generic static shapes expose
no universal contact normal, static incidents use the impacting part's speed and
store impactSpeedBasis=SOURCE_SPEED_STATIC so consumers cannot confuse the two.

0.1.4.1 tracks continued contact by the specific source tractor, trailer or
implement plus the target combination. A short target-wide guard still combines
multiple overlapping components from one physical crash. This allows a trailer
impact to register when an earlier tractor contact with the same vehicle remains
inside an oversized vehicle region.

0.1.4.0 records estimated FRONT, REAR and SIDE zones, including LEFT/CENTRE/
RIGHT, for multi-component tractors and implements. Vehicle-to-vehicle incidents
also record the corresponding zone on the other vehicle. Physical component
indices and normalized local positions are retained for later ADS integration.
NPC traffic has no standard Vehicle metadata, so its reciprocal target zone is
UNKNOWN. These are centre-projection estimates rather than PhysX contact points.

0.1.3.1 uses each vehicle or attachment's actual parent physics component for
its collision query. This fixes reversing a trailer or implement into NPC traffic
when the attachment root transform is separate from its physical component.

0.1.3.0 replaces the Accidents switch with Minimum Accident Speed. Available
values are Off, 2, 5, 10, 15, 20, 30 and 50 km/h. The threshold uses signed
closing speed; contacts moving apart or below the selected speed are ignored.
The menu converts these values to mph when miles are selected in game settings.

0.1.2.0 added impacts with other vehicles, trailers and implements, including
parked, same-farm and AI-operated equipment. Preserves the 0.1.1.1 slider fix.

In-game menu: Settings > Game Settings > Minimum Accident Speed.
The control sits immediately below the normal Traffic setting.
Default: Off. Existing saves with Accidents On migrate to 5 km/h. Save the game
to retain the setting and incident records.

Courtesy passing continues independently. Accidents only records significant
contacts between the locally driven vehicle/attachments and NPC road traffic
or other vehicles/equipment. Own attached equipment is excluded. One incident
is recorded for continued contact with the same target combination.
No wrecks, physics changes, charges, fines or insurance claims are applied.
Single-player incident detection remains unchanged. Buildings, fences, gates,
walls, trees, street furniture and other suitable static objects are detected.

IMPORTANT: Deselect the separate TrafficCollisionPhysics mod for this test.
Its independent wrecks and charges are not controlled by Courtesy's setting.

On an accepted incident, an information message appears and log.txt receives a
[TrafficCourtesy Incidents] INCIDENT entry. The last 100 diagnostic records and
setting are written to trafficCourtesy.xml in the savegame on a normal save.
Console diagnostics: drTCIncidents (latest 10); drTCAccidents on/off/status.
The existing drTCStatus / drTCEnable / drTCDisable commands control courtesy.

Test checklist:
1. With Accidents off, check normal NPC pull-over and passing behaviour.
2. Enable Accidents and drive a significant head-on/oblique NPC contact.
   Expect one notification and an incident log entry, with ordinary game physics.
3. Stay against the same NPC: no repeated records for continued contact.
4. Separate for at least 1.5 seconds, then make a distinct impact: a new record.
5. Try a gentle nudge and a clean close pass: neither should create an incident.
6. Try a trailer contact: the incident should identify the trailer separately.
7. Save and reload: the toggle and prior records should remain.
8. Turn Accidents off again: new diagnostic incidents should stop immediately.
9. Hit a parked tractor, then a separate trailer/implement: expect VEHICLE records.
10. Hit another tractor's attached trailer: TARGET should identify the trailer
    separately from its tractor. Multiple contacted parts should not duplicate it.
11. Let an AI-operated vehicle contact your stationary driven tractor.
12. Turn tightly with your own attachments: no self-collision incident.
13. With ADS 0.9.2.6 active, hit an NPC/static object and confirm the driven
    vehicle's ADS chassis condition falls once for the incident.
14. Hit another ADS-equipped player vehicle and confirm both vehicles receive
    condition loss, weighted by their relative masses.
15. Exclude a vehicle through ADS and confirm Traffic Courtesy records the
    incident without applying ADS condition loss to the excluded vehicle.

Vehicle records include both farm ownerships and persistent vehicle identifiers
where provided by the game. Older records without these fields remain readable.
Detection remains centred on the locally driven combination, including when it
is stationary. Unattended vehicle-to-vehicle crashes and multiplayer are not
enabled by this release.

Detection limits:
This uses exact overlap queries of each vehicle/attachment's size-based region
against kinematic traffic and dynamic vehicle shapes, with sampled signed
approach speed. It is not
a native PhysX contact report. Impact positions and zones are estimates, with
multi-component vehicle zones marked UNKNOWN. Severity is a provisional speed
band; fault is UNKNOWN. No real-world damage or insurance assessment is implied.
Folded equipment, unusual vehicle bounds and high-speed contacts need in-game
calibration. Static checks and mocked logic tests do not prove game behaviour.

TrafficCollisionPhysics was used as a technical reference for the detection
approach. Its wreck system and direct financial charge are not included.


Static collision exclusions

In Game Settings, open Manage collision exclusions below Minimum Accident
Speed. Choose Add exclusion, select the recent static incident by name, ID
and game time, and confirm Ignore this object. To restore detection, choose
Remove exclusion and confirm the rule. Changes apply immediately and are saved
to trafficCourtesyExclusions.xml. The entry describes a collider by its node
name and hierarchy. Prior incidents and insurance claims remain in the record.

For manual editing, run drTCObjects after a false static-object incident. In
log.txt, copy the
<exclude ... /> element from the EXCLUDE line for that incident. Create
trafficCourtesyExclusions.xml in that savegame folder and paste the element
inside the root element. Keep one root and add further exclusions inside it.

<?xml version="1.0" encoding="utf-8"?>
<trafficCourtesyExclusions>
    <exclude node="exampleFloorCollider" />
</trafficCourtesyExclusions>

Use exact, case-sensitive collision-node names. A node-only rule applies to
every static collider with that name in the save. Keep the optional hierarchy
from drTCObjects to narrow the match to the logged sequence of names. Objects
with identical names and hierarchies still share a rule. Close and reload the
save after editing the file. Remove the entry and reload to restore detection.

The file is optional. Matching static contacts produce no new Traffic Courtesy
incidents, ADS collision damage or RFA claims from Traffic Courtesy. The object
remains solid and earlier incidents and claims are retained. Use this feature
with single-player incident detection.

With Realistic Farm Administration (RFA), an excluded static collider can
also dismiss a linked third-party liability assessment. For a final decision
request a claim review in RFA. Only the amount the farm paid towards that
liability can be refunded. The original incident and any separate own-damage
decision are retained. An older claim needs enough saved information to
identify a single collider.

Development checks

From the Traffic Courtesy repository run these with Lua 5.4 or Lua 5.1.
    lua tests/test_static_exclusions.lua
    lua tests/test_ads_collision.lua
    lua tests/test_welsh_boundaries.lua
For the provider check pass the local trusted ADS 0.13.1.0 source directory
as the first argument to test_ads_collision.lua. The default uses simulated
records. The tests include intentional provider failures. Check the final
pass message and process exit code. The game still needs to verify the native
settings row, keyboard and gamepad focus, collision geometry and save reload.

Mod for Farming Simulator
Derwen Modding Licence v1.0 applies to original Derwen material. See LICENSE.txt.
