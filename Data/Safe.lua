local _, ns = ...

local function Swallow() end

-- a failing view must not interrupt the service flow that notifies it; the client's
-- handler still shows the error. No arguments: Lua 5.1 xpcall cannot pass them on.
function ns.Safe(fn)
  xpcall(fn, geterrorhandler and geterrorhandler() or Swallow)
end
