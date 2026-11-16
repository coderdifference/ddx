// Native drag/drop interface ownership and layout stay behind semantic inventory UI operations.
#include "common.h"
static bool (*full_swap)(const void *);
static void (*next_accepted)(void *, void *);
static void accepted(void *slot, void *drag) {
    uint8_t *mine = slot ? *(uint8_t **)((uint8_t *)slot + SLOT_ITEM) : NULL;
    const void *back = item_drag_item(drag);
    unsigned old = 0, changed = 0;
    bool patch = mine && back && full_swap && full_swap(mine) && full_swap(back);
    if (patch) {
        old = *(unsigned *)(mine + ITEM_TYPE_HASH);
        // A different type hash forces the native drop path to swap the entire item instead of stacking.
        changed = ~old;
        *(unsigned *)(mine + ITEM_TYPE_HASH) = changed;
    }
    next_accepted(slot, drag);
    uint8_t *now = slot ? *(uint8_t **)((uint8_t *)slot + SLOT_ITEM) : NULL;
    // The drop may replace the slot item; restore only the sentinel hash on the resulting item.
    if (patch && now && *(unsigned *)(now + ITEM_TYPE_HASH) == changed)
        *(unsigned *)(now + ITEM_TYPE_HASH) = old;
}
bool game_inventory_full_swap(bool (*predicate)(const void *)) {
    if (!predicate || full_swap)
        return false;
    if (!game_hook_wrap("InventoryItemSlotInterface::OnDropAccepted", (void *)accepted, (void **)&next_accepted))
        return false;
    full_swap = predicate;
    return true;
}
void *game_inventory_cell_inventory(void *cell) {
    return cell ? *(void **)((uint8_t *)cell + CELL_INVENTORY) : NULL;
}
void *game_inventory_cell_item(void *cell) {
    return cell ? *(void **)((uint8_t *)cell + CELL_ITEM) : NULL;
}
void *game_stash_empty_cell(void *realm) {
    static unsigned (*slots)(const void *);
    static uint8_t *(*item)(void *, unsigned);
    if (!slots)
        *(void **)&slots = sym("_ZNK9Inventory6System17GetTotalSlotCountEv");
    if (!item)
        *(void **)&item = sym("_ZN9Inventory6System20GetItemFromSlotIndexEj");
    void *inv = game_estate_storage(), *iface = realm ? *(void **)((uint8_t *)realm + REALM_INTERFACE) : NULL;
    if (!inv || !iface || !slots || !item || *(void **)((uint8_t *)iface + IFACE_SYSTEM) != inv)
        return NULL;
    unsigned n = slots(inv);
    for (unsigned i = 0; i < n; i++) {
        uint8_t *entry = item(inv, i);
        if (!entry || *(const int *)(entry + ITEM_AMOUNT) > 0)
            continue;
        uint8_t *slot = stash_view_storage_slot(iface, i);
        if (!slot || *(void **)(slot + SLOT_ITEM) != entry || slot[SLOT_PICKED])
            continue;
        // OnDrop receives the drop-target base, which is offset from the slot on Windows.
        uint8_t *target = slot + SLOT_DROP_THIS;
        if (game_inventory_cell_inventory(target) == inv)
            return target;
    }
    return NULL;
}
bool ui_realm_header_split(const char *title, const char *blank, const char *texture, bool (*placement)(Vec2 *)) {
    const uint8_t *show = sym("_ZN6TownUI5Panel14RealmInventory23PreChildrenShowInternalEv");
    const uint8_t *caller = call_site_return(show, GL(0x577, 0x567), NULL);
    return caller && ui_name_frame_split(caller, title, blank, texture, placement);
}
