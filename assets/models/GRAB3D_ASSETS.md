# Graphics upgrade: Grab3D assets

The following source models were downloaded from the Grab3D public CC0 catalog
(https://grab3d.com/api/v1/models.json). They are adapted for FDFD: geometry
decimated, original units and bearings fitted to gameplay collision dimensions,
embedded textures resized and compressed, and colors desaturated/weathered.
Godot import generates mesh LODs and keeps simple independent gameplay colliders.

| FDFD model | Source slug |
| --- | --- |
| sedan, car_wreck | 1990s-sedan |
| pickup | pickup-truck |
| box_truck, box_truck_climb | delivery-truck |
| fire_truck | fire-truck |
| tow_truck | tow-truck |
| dump_truck | dump-truck |
| police_car | 1990s-police-car |
| suv | 1990s-suv |
| armored_truck | armored-truck |
| dumpster, dumpster_climb | dumpster |
| hydrant | fire-hydrant |
| bollard | bollard |
| bench | park-bench |
| traffic_cone | traffic-cone |
| trash_can | trash-can |
| box_pile | cardboard-box-stack |
| barrel | metal-barrel |
| sawhorse | sawhorse |
| planter | street-planter |
| jersey_barrier | jersey-barrier |
| hedge | hedge |
| transformer_box | transformer-box |
| container_20ft, container_40ft | shipping-container-proz |
| vending_climb | vending-machine |
| crate | wooden-crate |
| brick_wall_low | brick-wall |
| pallet_stack | wooden-pallet |

The flatbed uses the existing FDFD model with original additional deck boards,
tie-downs and wheel-hub detail. Ladder graphics were created for climbable
replacements; the climb interaction, markers and collision remain separate.

Sources can be found at https://grab3d.com/dl/<slug>/LICENSE.txt and
https://grab3d.com/dl/<slug>/manifest.json. Grab3D identifies its catalog as
CC0-1.0: https://creativecommons.org/publicdomain/zero/1.0/.

Do not regenerate replacement assets with the legacy Blender procedural asset
scripts unless intentionally restoring the earlier visual style.
