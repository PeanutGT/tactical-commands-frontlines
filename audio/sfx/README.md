# Sound effects

Drop a file named after a sound here to replace the built-in placeholder
(`scripts/audio/sfx.gd` synthesises one for every sound that has no file).
`.ogg` is preferred, `.wav` also works. Several versions of one sound are
called `rifle_1`, `rifle_2` ... and take turns.

The six sounds of the fighting (rifle to armor_hit) are built by
`python audio_src/build.py`, then `python audio_src/build.py --install` copies
the candidates named in `audio_src/picked.json` here. Names:

| Name | When |
|---|---|
| rifle | a rifle fires |
| mg | a machine gun fires (each file is a burst of three) |
| cannon | a tank gun, AT gun, artillery piece or launcher fires |
| explosion | a shell or other blast goes off |
| near_miss | a bullet strikes the ground |
| armor_hit | a bullet or shell strikes armour |
| vehicle_lost | a vehicle destroyed on screen |
| deploy | a player card played |
| order | the player gives an order |
| alert | a player unit under attack off screen |
| capture | the player takes a point |
| lost_point | the enemy takes a point |
| victory / defeat | end of the match |
| click | menu buttons |
