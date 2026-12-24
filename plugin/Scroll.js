.pragma library

// Scroll `flickable` just far enough to show `item` (any item inside its content), with `gap` px to spare. false when `item` is
// not inside it (nothing moved).
function revealIn(flickable, item, gap) {
  if (!flickable || !item || !flickable.contentItem) return false
  for (var up = item; up; up = up.parent) {
    if (up !== flickable.contentItem) continue
    var top = item.mapToItem(flickable.contentItem, 0, 0).y
    var bottom = top + item.height
    if (top < flickable.contentY) flickable.contentY = Math.max(0, top - gap)
    else if (bottom > flickable.contentY + flickable.height) flickable.contentY = Math.max(0, Math.min(flickable.contentHeight - flickable.height, bottom - flickable.height + gap))
    return true
  }
  return false
}
