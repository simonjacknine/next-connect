local _, NS = ...

-- A recycled row must lose its macro synchronously. Ask for fresh geometry
-- only after the click, unless a newer layout or activation superseded it.
function NS.RecheckRows(p)
    if p.recheck or not p.active then return end
    local epoch = p.epoch
    local function recheck()
        if p.recheck ~= recheck then return end
        p.recheck = nil
        if NS.Current(p,epoch) and not InCombatLockdown() then NS.SyncRows(p) end
    end
    p.recheck = recheck
    C_Timer.After(0,recheck)
end

-- Adapters measure visible rows in UIParent units in their layout callback.
-- The Core validates and copies the geometry and owns all secure frames.
function NS.AttachRows(p,epoch)
    local handle, reason = NS.overlay.Open(p.logical,function(rowId,questID)
        if not NS.Current(p,epoch) or InCombatLockdown() then return false end
        local ok,current = pcall(p.current,rowId,questID)
        if ok and NS.Readable(current) and current == true then return true end
        if NS.Current(p,epoch) then NS.RecheckRows(p) end
        return false
    end,p.id)
    p.overlay = handle
    return handle,reason
end

function NS.SyncRows(p)
    if not p.overlay or not p.active or InCombatLockdown() or p.drawing then return nil,"INACTIVE" end
    p.recheck = nil
    p.drawing = true
    local ok, rows = pcall(p.rows)
    p.drawing = nil
    if not p.overlay or not p.active then return nil,"INACTIVE" end
    local updated, reason
    if ok then
        updated, reason = NS.overlay.Update(p.overlay,rows)
    else
        NS.overlay.Update(p.overlay,{})
        reason = "LAYOUT_FAILED"
    end
    -- Activation already has a lifecycle transaction. Subsequent host layout
    -- events need the same fault containment without triggering a retry timer.
    if not p.busy then
        if updated then
            p.failures = 0
            NS.Status(p,"ACTIVE")
        else
            p.failures = p.failures+1
            if p.failures >= 3 then
                NS.Stop(p)
                NS.Status(p,"QUARANTINED",reason)
            else
                NS.Status(p,"ERROR",reason)
            end
        end
    end
    return updated, reason
end

function NS.ReleaseRows(p)
    NS.overlay.Close(p.overlay)
    p.overlay, p.recheck = nil, nil
end
