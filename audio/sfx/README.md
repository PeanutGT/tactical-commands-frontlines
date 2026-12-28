# Sound effects

Drop a file named after a sound here to replace the built-in placeholder
(`scripts/audio/sfx.gd` synthesises one for every sound that has no file).
`.ogg` is preferred, `.wav` also works. Several versions of one sound are
called `rifle_a_1`, `rifle_a_2`, `rifle_b_1` ...: the letter is a different
recording, the number a version of it. All of them are mixed at random, but a
gun (rifle, mg, cannon) keeps to one letter for as long as it stands still.

The eight sounds of the fighting (rifle to armor_pierce) are built by
`python audio_src/build.py`, then `python audio_src/build.py --install` copies
the candidates named in `audio_src/picked.json` here. Names:

| Name | When |
|---|---|
| rifle | a rifle fires |
| mg | a machine gun fires (each file is a burst of three) |
| cannon | a tank gun, AT gun, artillery piece or launcher fires |
| explosion | a shell or other blast goes off |
| near_miss | a bullet strikes the ground |
| armor_ping | a bullet strikes armour |
| armor_bounce | a shell strikes armour without going through |
| armor_pierce | a shell goes through armour |
| tank_drive | loop: a tracked vehicle driving |
| truck_drive | loop: a wheeled vehicle driving |
| engine_idle | loop: a vehicle standing with its engine on |
| vehicle_lost | a vehicle destroyed on screen |
| deploy | a player card played |
| order | the player gives an order |
| alert | a player unit under attack off screen |
| capture | the player takes a point |
| lost_point | the enemy takes a point, or the player's falls free |
| victory / defeat | end of the match |
| click | menu buttons |
