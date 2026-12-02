const std = @import("std");
// This Zig has no std.crypto.random; compat goes to the platform CSPRNG.
const compat = @import("compat.zig");

/// Crypto API
/// Cryptographic operations
pub const Crypto = struct {
    allocator: std.mem.Allocator,

    pub fn init(allocator: std.mem.Allocator) Crypto {
        return .{ .allocator = allocator };
    }

    /// Generate random bytes
    pub fn randomBytes(self: *Crypto, len: usize) ![]u8 {
        const bytes = try self.allocator.alloc(u8, len);
        compat.randomBytes(bytes);
        return bytes;
    }

    /// Hash data using SHA-256
    pub fn sha256(self: *Crypto, data: []const u8) ![32]u8 {
        _ = self;
        var hash: [32]u8 = undefined;
        std.crypto.hash.sha2.Sha256.hash(data, &hash, .{});
        return hash;
    }

    /// Hash data using SHA-512
    pub fn sha512(self: *Crypto, data: []const u8) ![64]u8 {
        _ = self;
        var hash: [64]u8 = undefined;
        std.crypto.hash.sha2.Sha512.hash(data, &hash, .{});
        return hash;
    }

    /// Hash data using Blake3
    pub fn blake3(self: *Crypto, data: []const u8) ![32]u8 {
        _ = self;
        var hash: [32]u8 = undefined;
        std.crypto.hash.Blake3.hash(data, &hash, .{});
        return hash;
    }

    /// HMAC-SHA256
    pub fn hmacSha256(self: *Crypto, key: []const u8, data: []const u8) ![32]u8 {
        _ = self;
        var mac: [32]u8 = undefined;
        std.crypto.auth.hmac.sha2.HmacSha256.create(&mac, data, key);
        return mac;
    }

    /// Encrypt data using AES-256-GCM
    pub fn encryptAesGcm(self: *Crypto, key: [32]u8, nonce: [12]u8, data: []const u8, ad: []const u8) ![]u8 {
        const ciphertext = try self.allocator.alloc(u8, data.len + 16); // +16 for tag
        errdefer self.allocator.free(ciphertext);

        std.crypto.aead.aes_gcm.Aes256Gcm.encrypt(
            ciphertext[0..data.len],
            ciphertext[data.len..][0..16],
            data,
            ad,
            nonce,
            key,
        );

        return ciphertext;
    }

    /// Decrypt data using AES-256-GCM
    pub fn decryptAesGcm(self: *Crypto, key: [32]u8, nonce: [12]u8, ciphertext: []const u8, ad: []const u8) ![]u8 {
        if (ciphertext.len < 16) return error.InvalidCiphertext;

        const data_len = ciphertext.len - 16;
        const plaintext = try self.allocator.alloc(u8, data_len);
        errdefer self.allocator.free(plaintext);

        try std.crypto.aead.aes_gcm.Aes256Gcm.decrypt(
            plaintext,
            ciphertext[0..data_len],
            ciphertext[data_len..][0..16].*,
            ad,
            nonce,
            key,
        );

        return plaintext;
    }

    /// Generate key pair for X25519 key exchange.
    /// Previously called `compat.randomBytes([32]u8{})` which passes a
    /// zero-filled buffer BY VALUE to a fill function. The buffer was never
    /// updated and the "seed" remained all zeros — producing deterministic,
    /// attacker-predictable keys. We now fill a mutable buffer by pointer.
    pub fn generateX25519KeyPair(self: *Crypto) !KeyPair {
        _ = self;
        var seed: [32]u8 = undefined;
        defer std.crypto.secureZero(u8, &seed);
        compat.randomBytes(&seed);
        // 0.17 calls this operation `generateDeterministic` and returns an
        // error union. Zig's 0.18 development line keeps the operation but
        // proves the identity-element check internally, so the return value
        // is no longer fallible. Keep both toolchains source-compatible and
        // preserve the old check when it exists.
        const generated = std.crypto.dh.X25519.KeyPair.generateDeterministic(seed);
        const kp = switch (@typeInfo(@TypeOf(generated))) {
            .error_union => generated catch |err| return err,
            else => generated,
        };

        return KeyPair{
            .public_key = kp.public_key,
            .secret_key = kp.secret_key,
        };
    }

    /// Perform X25519 key exchange
    pub fn x25519(self: *Crypto, secret_key: [32]u8, public_key: [32]u8) ![32]u8 {
        _ = self;
        return try std.crypto.dh.X25519.scalarmult(secret_key, public_key);
    }

    /// Sign data using Ed25519
    pub fn signEd25519(self: *Crypto, secret_key: [64]u8, data: []const u8) ![64]u8 {
        _ = self;
        const secret = try std.crypto.sign.Ed25519.SecretKey.fromBytes(secret_key);
        const kp = try std.crypto.sign.Ed25519.KeyPair.fromSecretKey(secret);
        const signature = try kp.sign(data, null);
        return signature.toBytes();
    }

    /// Verify Ed25519 signature
    pub fn verifyEd25519(self: *Crypto, public_key: [32]u8, data: []const u8, signature: [64]u8) !bool {
        _ = self;
        const key = std.crypto.sign.Ed25519.PublicKey.fromBytes(public_key) catch return false;
        const sig = std.crypto.sign.Ed25519.Signature.fromBytes(signature);
        std.crypto.sign.Ed25519.Signature.verify(sig, data, key) catch return false;
        return true;
    }

    /// Password hashing using Argon2id with OWASP recommended minimum parameters
    /// (m = 19 MiB, t = 2, p = 1).
    pub fn hashPassword(self: *Crypto, password: []const u8, salt: [16]u8) ![32]u8 {
        var hash: [32]u8 = undefined;
        try std.crypto.pwhash.argon2.kdf(
            self.allocator,
            &hash,
            password,
            &salt,
            .{ .t = 2, .m = 19456, .p = 1 },
            .argon2id,
        );
        return hash;
    }

    /// Verify password against hash using constant-time comparison.
    pub fn verifyPassword(self: *Crypto, password: []const u8, salt: [16]u8, expected_hash: [32]u8) !bool {
        const computed_hash = try self.hashPassword(password, salt);
        return std.crypto.timing_safe.eql([32]u8, computed_hash, expected_hash);
    }
};

pub const KeyPair = struct {
    public_key: [32]u8,
    secret_key: [32]u8,
};

// Tests
test "Crypto init" {
    const allocator = std.testing.allocator;
    const crypto = Crypto.init(allocator);
    _ = crypto;
}

test "Random bytes generation" {
    const allocator = std.testing.allocator;
    var crypto = Crypto.init(allocator);

    const bytes = try crypto.randomBytes(32);
    defer allocator.free(bytes);

    try std.testing.expect(bytes.len == 32);
}

test "SHA-256 hashing" {
    const allocator = std.testing.allocator;
    var crypto = Crypto.init(allocator);

    const hash = try crypto.sha256("Hello, World!");

    // Verify it's not all zeros
    var all_zeros = true;
    for (hash) |byte| {
        if (byte != 0) {
            all_zeros = false;
            break;
        }
    }
    try std.testing.expect(!all_zeros);
}

test "X25519 key generation and exchange" {
    var crypto = Crypto.init(std.testing.allocator);
    const alice = try crypto.generateX25519KeyPair();
    const bob = try crypto.generateX25519KeyPair();
    const shared = try crypto.x25519(alice.secret_key, bob.public_key);
    const zero = std.mem.zeroes([32]u8);
    try std.testing.expect(!std.mem.eql(u8, &shared, &zero));
}

test "X25519 exchange rejects an identity public key" {
    var crypto = Crypto.init(std.testing.allocator);
    const pair = try crypto.generateX25519KeyPair();
    const identity = std.mem.zeroes([32]u8);

    // `scalarmult` remains fallible on Zig 0.18: this check rejects a
    // low-order attacker-selected public key and must not be stripped with
    // the now-infallible key-generation operation.
    try std.testing.expectError(error.IdentityElement, crypto.x25519(pair.secret_key, identity));
}

test "Ed25519 signing and verification" {
    var crypto = Crypto.init(std.testing.allocator);
    const seed: [32]u8 = @splat(0x42);
    const pair = try std.crypto.sign.Ed25519.KeyPair.generateDeterministic(seed);
    const signature = try crypto.signEd25519(pair.secret_key.toBytes(), "Craft");

    try std.testing.expect(try crypto.verifyEd25519(pair.public_key.toBytes(), "Craft", signature));
    try std.testing.expect(!(try crypto.verifyEd25519(pair.public_key.toBytes(), "craft", signature)));
}
