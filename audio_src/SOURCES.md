# Where the raw recordings come from

Only recordings a recipe uses are listed. All are CC0 1.0 (checked on each
source page, 2026-12-25), so no credit is owed. The files stay out of git:
download them again into `audio_src/raw/` and compare the SHA-256.

The Freesound files are its public previews (MP3, 128 kbps); the originals need
an account and would sound a little cleaner.

| File | Title | Author | Source | Licence | Downloaded | SHA-256 |
|---|---|---|---|---|---|---|
| fs385785.mp3 | Rifle Shot (M1 Garand) | Rijam | https://freesound.org/s/385785/ | CC0 | 2026-12-25 | `b98a95f1cd821704ef33e8091d56bd16143410f66ecd6d8825d0d9193ad2c370` |
| fs427597.mp3 | AR15 rifle shot from 50 yards away | michorvath | https://freesound.org/s/427597/ | CC0 | 2026-12-25 | `1fc5baed2c7edd882d7557fb4645bef043447bc2aae8ee0c11f91ba4ee0c35d1` |
| fs675665.mp3 | S05-12 Rifle shot at some distance.wav | craigsmith | https://freesound.org/s/675665/ | CC0 | 2026-12-25 | `3151380a0b3c52d24d551c0115d6cc71e0a9705288f7d814028f99f3e568b2f7` |
| fs482121.mp3 | Machine Gun Burst | qubodup | https://freesound.org/s/482121/ | CC0 | 2026-12-25 | `f9a8f10201b5ea61a8658e8ccd81def98dd86b3b8f11a0ae75b1b76439405c84` |
| fs239138.mp3 | 50 Cal MG | qubodup | https://freesound.org/s/239138/ | CC0 | 2026-12-25 | `80d46f0efe1e8f1cafdbc64cec2b4c2918ed25947f49bf6a494de22ca7a61489` |
| fs486032.mp3 | R12-38-Large Artillery Gun.wav | craigsmith | https://freesound.org/s/486032/ | CC0 | 2026-12-25 | `60d3a926809c4848af47ce10d255ba7b03cff9ee37265e85dfd665d756259547` |
| fs486030.mp3 | R12-36-155mm Howitzer Fires.wav | craigsmith | https://freesound.org/s/486030/ | CC0 | 2026-12-25 | `791ed90f2fe3c48b28f4ec1f4d446e05967636b2cf490300f14d867cfe5c029a` |
| fs161341.mp3 | Howitzer Artillery Gun Shot Sound Effect 03 | qubodup | https://freesound.org/s/161341/ | CC0 | 2026-12-25 | `43dbcaa759c5b8bf4bb97dfbe9b126af53b11b0029eb1f447987ea87dfe9b598` |
| fs97896.mp3 | Explosion at a construction site.wav | Ohrwurm | https://freesound.org/s/97896/ | CC0 | 2026-12-25 | `6445042e60b69035ae21596f72578ada0be3ea2c9bd01b087da7772c8def3878` |
| fs264031.mp3 | low mid afar explosion 1.wav | Logicogonist | https://freesound.org/s/264031/ | CC0 | 2026-12-25 | `0f65a97e7321e58996ef4d2c18e8984aa8cf001d4fc4d1bb9e0202f89481e492` |
| fs39069.mp3 | explosion.2.wav | alienbomb | https://freesound.org/s/39069/ | CC0 | 2026-12-25 | `52732035f91a35496df6970244cdf6fb5c6b63d30631c13850a8fefddbe9c936` |
| fs505238.mp3 | Whizzby | Daleonfire | https://freesound.org/s/505238/ | CC0 | 2026-12-25 | `846a5e98e516506d7e88f9f416720bef07a96b41be4b742a0ec908b90ed5ffe6` |
| fs634884.mp3 | fx_ricochet.wav | harrisonlace | https://freesound.org/s/634884/ | CC0 | 2026-12-25 | `013217c8099f2300c1b9e003a402ac7fa5e145324e909b6d9c0e591969e9df2d` |
| fs30932.mp3 | bullet ricochet.wav | aust_paul | https://freesound.org/s/30932/ | CC0 | 2026-12-25 | `0f2f5dabd889884b77e445f4264a5873a6e8a713a9076503a071f1d3a746f9b1` |
| 100-CC0-wood-metal-SFX.zip (unpack into `raw/metal/`) | 100 CC0 metal and wood SFX | rubberduck | https://opengameart.org/content/100-cc0-metal-and-wood-sfx | CC0 | 2026-12-25 | `be6eba63b03409ac0c77787a956b1503a7c186403d04aef9725c52644a4b7878` |

The low thumps, noise tails, bullet snap, whizz (near_miss b) and ringing plate
(armor_hit b) are computed by `build.py`; nobody else's recording is in them.
