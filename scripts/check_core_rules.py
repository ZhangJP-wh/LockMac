#!/usr/bin/env python3
"""Mirror of LockMiniCore rules so they can be checked without Xcode.

Keep this file in step with Core/Sources/LockMiniCore.
"""

from __future__ import annotations

TOKEN_LEN = 32
NONCE_LEN = 8

KNOWN_MINI = {
    "Macmini5,1", "Macmini5,2", "Macmini5,3",
    "Macmini6,1", "Macmini6,2",
    "Macmini7,1",
    "Macmini8,1",
    "Macmini9,1",
    "Mac14,3",
    "Mac14,12",
    "Mac16,10",
    "Mac16,11",
}
KNOWN_NOTEBOOK = {
    "MacBookAir9,1", "MacBookAir10,1",
    "Mac14,2", "Mac14,15",
    "Mac15,12", "Mac15,13",
    "Mac16,12", "Mac16,13",
    "Mac14,5", "Mac14,6", "Mac14,7", "Mac14,9", "Mac14,10",
    "Mac15,3", "Mac15,6", "Mac15,7", "Mac15,8", "Mac15,9", "Mac15,10", "Mac15,11",
    "Mac16,1", "Mac16,5", "Mac16,6", "Mac16,7", "Mac16,8",
}
KNOWN_OTHER = {
    "Mac15,4",
    "Mac13,1", "Mac13,2", "Mac14,13", "Mac14,14", "Mac15,14", "Mac16,9",
    "Mac14,8",
    "iMacPro1,1",
}


def decide_mac_family(model: str, marketing: str | None) -> str:
    model = model.strip()
    if model.startswith("MacBook") or model in KNOWN_NOTEBOOK:
        id_kind = "notebook"
    elif model.startswith("iMac") or model.startswith("MacPro") or model in KNOWN_OTHER:
        id_kind = "other"
    elif model.startswith("Macmini") or model in KNOWN_MINI:
        id_kind = "mini"
    else:
        id_kind = "unknown"

    hint = "none"
    if marketing:
        value = marketing.lower()
        if "macbook" in value:
            hint = "notebook"
        elif "mac mini" in value:
            hint = "mini"
        elif "imac" in value or "mac pro" in value or "mac studio" in value:
            hint = "other"

    if id_kind == "notebook" or hint == "notebook":
        return "refuseNotebook"
    if id_kind == "other" or hint == "other":
        return "refuseOther"
    if id_kind == "mini" or hint == "mini":
        return "allow"
    return "unknown"


def decide_proximity(rssi: int, minimum: int) -> str:
    if rssi == 127 or rssi < -120 or rssi > 20:
        return "unknown"
    if rssi >= minimum:
        return "nearby"
    return "tooFar"


def tokens_match(lhs: bytes, rhs: bytes) -> bool:
    if len(lhs) != len(rhs):
        return False
    diff = 0
    for a, b in zip(lhs, rhs):
        diff |= a ^ b
    return diff == 0


def encode_pair(code: str) -> bytes | None:
    if len(code) != 6 or any(c < "0" or c > "9" for c in code):
        return None
    return bytes([0x01]) + code.encode("ascii")


def encode_lock(token: bytes, nonce: bytes, rssi: int) -> bytes:
    assert len(token) == TOKEN_LEN
    assert len(nonce) == NONCE_LEN
    rssi_byte = rssi & 0xFF
    return bytes([0x02]) + token + nonce + bytes([rssi_byte])


def main() -> None:
    assert encode_pair("123456") == bytes([0x01, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36])
    assert encode_pair("12345") is None
    assert encode_pair("12345A") is None
    token = bytes([0xAB]) * 32
    nonce = bytes([0x11]) * 8
    locked = encode_lock(token, nonce, -62)
    assert len(locked) == 42
    assert locked[0] == 0x02
    assert locked[-1] == (-62) & 0xFF
    assert tokens_match(token, token)
    assert not tokens_match(token, bytes([0xAB]) * 31 + bytes([0xAC]))
    assert not tokens_match(b"\x01", b"\x01\x02")

    assert decide_proximity(-70, -70) == "nearby"
    assert decide_proximity(-71, -70) == "tooFar"
    assert decide_proximity(127, -70) == "unknown"
    assert decide_proximity(0, -70) == "nearby"
    assert decide_proximity(-85, -85) == "nearby"
    assert decide_proximity(-86, -85) == "tooFar"

    cases = {
        ("Mac14,3", None): "allow",
        ("Mac14,12", None): "allow",
        ("Mac16,10", "Mac mini"): "allow",
        ("Mac16,11", None): "allow",
        ("Macmini9,1", None): "allow",
        ("Mac99,1", "Mac mini (future)"): "allow",
        ("Mac14,2", None): "refuseNotebook",
        ("MacBookAir10,1", None): "refuseNotebook",
        ("Mac14,3", "MacBook Air"): "refuseNotebook",
        ("Mac99,9", "MacBook Air"): "refuseNotebook",
        ("iMac21,1", None): "refuseOther",
        ("Mac15,4", None): "refuseOther",
        ("Mac14,13", "Mac Studio"): "refuseOther",
        ("Mac99,1", None): "unknown",
    }
    for (model, marketing), expected in cases.items():
        got = decide_mac_family(model, marketing)
        assert got == expected, (model, marketing, got, expected)

    assert "Mac14,3" not in KNOWN_NOTEBOOK
    assert "Mac14,3" not in KNOWN_OTHER
    print("core rules ok")


if __name__ == "__main__":
    main()
