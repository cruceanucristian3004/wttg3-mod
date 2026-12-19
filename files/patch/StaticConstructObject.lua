-- WTTG3 Steam build 24275009 StaticConstructObject_Internal resolver.
-- REQUIRED: scripts/Test-WTTG3CompatibilitySignature.ps1 must first validate
-- the complete host SHA-256 against the build-specific supported-build record.
-- UE4SS signature Lua has no cryptographic host-hash primitive, so this file
-- is distributed only with the build-24275009 package and relies on that gate.

function Register()
    return "4C 8B DC 55 53 41 56 49 8D AB ?? ?? ?? ?? 48 81 EC ?? ?? ?? ?? 48 8B 05 ?? ?? ?? ?? 48 33 C4 48 89 85 ?? ?? ?? ?? 8B 41 70 33 DB 49 89 73 10 49 89 7B 18 48 8B F9 4D 89 63 20 44 8B 61 18 4D 89 6B E0 4C 8B 69 08 4D 89 7B D8 4C 8B 39 89 44 24 68 41 F7 87 D4 00 00 00 80 00 00 10"
end

function OnMatchFound(MatchAddress)
    -- The mandatory external validator establishes the supported complete
    -- hash, one unique match, .text containment, and exact function-start RVA.
    return MatchAddress
end
