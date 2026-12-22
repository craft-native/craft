//! The `iap` bridge's action names and capability table, alone.
//!
//! Split out of `bridge_iap.zig` so `capability_registry.zig` can list
//! StoreKit capabilities without exporting ObjC observer/delegate callbacks
//! into non-macOS and `-Dbridges=core` builds.

const capabilities = @import("capabilities.zig");

pub const A = struct {
    pub const is_available = "isAvailable";
    pub const get_products = "getProducts";
    pub const purchase = "purchase";
    pub const restore_purchases = "restorePurchases";
    pub const finish_transaction = "finishTransaction";
    pub const get_receipt_data = "getReceiptData";
};

pub const capability_actions = [_]capabilities.ActionDecl{
    .{ .name = A.is_available, .reply = .result },
    .{ .name = A.get_products, .reply = .result },
    .{ .name = A.purchase, .reply = .result },
    .{ .name = A.restore_purchases, .reply = .result },
    .{ .name = A.finish_transaction, .reply = .result },
    .{ .name = A.get_receipt_data, .reply = .result },
};
