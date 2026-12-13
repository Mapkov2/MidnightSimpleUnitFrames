-- menu_editor_reason_known_gaps.lua: the known gaps of menu_editor_reason_contract_smoke.lua.
--
-- The greyed editor rows that give no reason yet, as that test names them: scope/part/label (state of the switches, saved key),
-- each after the clients it is greyed on (M Mainline, V Vanilla, T TBC, P Mists, F Forever). The test fails on a greyed row
-- without a reason that is not listed here for its client, and on a listed row that is no longer one. Take a row or a
-- client's letter off once the row gives its reason; never add one to make the test pass.
return [==[
]==]
