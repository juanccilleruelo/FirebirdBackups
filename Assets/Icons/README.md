# FirebirdBackups icon assets

`FirebirdBackups-v2.ico` is the Windows application icon currently used by the
Delphi project. It contains 16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 96, 128
and 256 pixel images, stored as uncompressed bitmap entries for compatibility
with RAD Studio's resource compiler. `FirebirdBackups-v2-Master.png` is its
source master asset.

`FirebirdBackups.ico` and `FirebirdBackups-Icon-Master.png` are retained as the
first icon iteration; the `.ico` contains the same resolution set.
`Store/` contains transparent PNG derivatives of `FirebirdBackups-v2` for common
Windows and store package requirements: 16, 24, 32, 48, 64, 72, 96, 120, 128,
144, 152, 180, 192, 256 and 512 pixels.

The main form toolbar uses `database--plus-24.png`. The 16 and 32 pixel variants
are kept as `database--plus.png` and `database--plus-32.png`. These icons derive
from Fugue Icons; see `ATTRIBUTIONS.md`.

The server-status card uses `server-running-32.png` and
`server-not-running-32.png`.

The database tree uses `schedule-active-16.png` and
`schedule-inactive-16.png` for the root-node schedule state. They derive from
the Fugue Icons `tick.png` and `cross.png`; the inactive icon is a grayscale
recolor of the cross. Both are embedded in the `DatabaseStateImages` image list
in `Source/Forms/Main.dfm`.

`FirebirdBackups.rc` compiles to `FirebirdBackupsIcon.res`, which is linked by
the DPR for the application icon. If `FirebirdBackups-v2.ico` changes, rebuild
that resource file with `brcc32` before rebuilding the Delphi project.

The icon depicts a Firebird, a protected database and a backup/retention mark.
