-- CommsBridge loader (Saved Games\DCS...\Scripts\Hooks\CommsBridge.lua)
-- The mod lives in Saved Games\DCS...\Mods\tech\CommsBridge\.
-- To uninstall: delete this file and that folder.
local main = lfs.writedir() .. 'Mods/tech/CommsBridge/CommsBridge.lua'
if lfs.attributes(main) then
    local ok, err = pcall(dofile, main)
    if not ok then pcall(log.write, 'COMMSBRIDGE', log.ERROR, 'load failed: ' .. tostring(err)) end
else
    pcall(log.write, 'COMMSBRIDGE', log.ERROR, 'not found: ' .. main)
end
