WTTG3_Patch
Version 1.0.0

A community compatibility patch that allows UE4SS to initialize in Welcome to the Game III.

WHAT THIS DOES

Stock UE4SS cannot resolve StaticConstructObject_Internal in the supported WTTG3 build and eventually reports:

PS scan timed out

WTTG3_Patch supplies the missing validated UE4SS signature.

REQUIREMENTS

- Welcome to the Game III on Steam
- Steam build 24275009
- Executable SHA-256:
  125E1C8EE3CB0EEB78A1058C69F25D2B16B18849523D6530A345547F132CA085
- Official UE4SS experimental build:
  3.0.1-1012-gc838a8ac
- Windows x64

INSTALLATION

1. Download the required official UE4SS experimental build separately.

2. Extract UE4SS into:

   Welcome to the Game III\WTTGSD\Binaries\Win64

3. Confirm these files exist:

   WTTGSD\Binaries\Win64\dwmapi.dll
   WTTGSD\Binaries\Win64\ue4ss\UE4SS.dll

4. Extract WTTG3_Patch directly into the root:

   Welcome to the Game III

5. Allow Windows to merge the WTTGSD folders.

6. Confirm this file exists:

   WTTGSD\Binaries\Win64\ue4ss\UE4SS_Signatures\StaticConstructObject.lua

7. Launch the game normally through Steam.

Do not place the entire WTTG3_Patch ZIP inside the Win64 folder. Do not place StaticConstructObject.lua in the Mods folder.

LOG LOCATION

UE4SS.log should appear at:

WTTGSD\Binaries\Win64\ue4ss\UE4SS.log

A successful startup should include a line showing that StaticConstructObject_Internal was resolved through a Lua script.

REMOVAL

Delete only:

WTTGSD\Binaries\Win64\ue4ss\UE4SS_Signatures\StaticConstructObject.lua

UE4SS can remain installed. Remove UE4SS separately only if you also want to uninstall UE4SS itself.

GAME UPDATES

WTTG3 updates may break this patch.

Do not continue using this version after the game updates unless Steam build 24275009 and executable SHA-256 125E1C8EE3CB0EEB78A1058C69F25D2B16B18849523D6530A345547F132CA085 still match.

CONFLICTS

Another mod may already install its own:

UE4SS_Signatures\StaticConstructObject.lua

Do not combine or overwrite different versions of that file blindly. Keep only the version intended for the exact supported game build.

DISCLAIMER

- Community-created compatibility patch
- Not affiliated with Reflect Studios
- Not affiliated with Epic Games
- Not affiliated with UE4SS
- Requires UE4SS but does not include it
- Does not modify the WTTG3 executable on disk
- Does not include game assets
- Use at your own risk
