#!/usr/bin/env python3
"""Post-build verification for the injected WeChat IPA."""
import argparse
import plistlib
import struct
import sys
import zipfile

FAILS = []
WARNS = []
PASSES = []


def ok(msg):
    PASSES.append(msg)
    print("[PASS]", msg)


def fail(msg):
    FAILS.append(msg)
    print("[FAIL]", msg)


def warn(msg):
    WARNS.append(msg)
    print("[WARN]", msg)


def parse_thin(data, base, results):
    if base + 32 > len(data):
        return "truncated Mach-O header"
    magic = struct.unpack_from("<I", data, base)[0]
    if magic != 0xFEEDFACF:
        if magic == 0xFEEDFACE:
            return "32-bit Mach-O not supported"
        return "bad Mach-O magic 0x%08x" % magic
    ncmds, sizeofcmds = struct.unpack_from("<II", data, base + 16)
    off = base + 32
    end = off + sizeofcmds
    if end > len(data):
        return "load commands exceed file size"
    for _ in range(ncmds):
        if off + 8 > end:
            return "truncated load command"
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmdsize < 8 or off + cmdsize > end:
            return "invalid load command size"
        if cmd in (0x0C, 0x80000018, 0x8000001F):
            if cmdsize >= 12:
                name_off = struct.unpack_from("<I", data, off + 8)[0]
                if name_off < cmdsize:
                    raw = data[off + name_off:off + cmdsize]
                    name = raw.split(b"\0", 1)[0].decode("utf-8", "replace")
                    results.append(name)
        off += cmdsize
    return None


def parse_macho(data):
    """Return (list_of_dylib_paths, error_or_None)."""
    if len(data) < 8:
        return [], "file too small"
    magic_be = struct.unpack_from(">I", data, 0)[0]
    results = []
    if magic_be in (0xCAFEBABE, 0xCAFEBABF):
        nfat = struct.unpack_from(">I", data, 4)[0]
        entry_size = 20 if magic_be == 0xCAFEBABE else 32
        if 8 + nfat * entry_size > len(data):
            return [], "truncated fat header"
        for i in range(nfat):
            p = 8 + i * entry_size
            if magic_be == 0xCAFEBABE:
                cputype, cpusubtype, offset, size, align = struct.unpack_from(">IIIII", data, p)
            else:
                cputype, cpusubtype, offset, size, align, _r = struct.unpack_from(">IIQQII", data, p)
            err = parse_thin(data[offset:offset + size], 0, results)
            if err:
                return results, "arch %d: %s" % (i, err)
        return results, None
    err = parse_thin(data, 0, results)
    return results, err


def macho_archs(data):
    if len(data) < 8:
        return []
    magic_be = struct.unpack_from(">I", data, 0)[0]
    if magic_be == 0xCAFEBABE:
        nfat = struct.unpack_from(">I", data, 4)[0]
        return [struct.unpack_from(">I", data, 8 + i * 20)[0] for i in range(nfat)
                if 8 + (i + 1) * 20 <= len(data)]
    if magic_be == 0xCAFEBABF:
        nfat = struct.unpack_from(">I", data, 4)[0]
        return [struct.unpack_from(">I", data, 8 + i * 32)[0] for i in range(nfat)
                if 8 + (i + 1) * 32 <= len(data)]
    magic_le = struct.unpack_from("<I", data, 0)[0]
    if magic_le == 0xFEEDFACF:
        return [struct.unpack_from("<I", data, 4)[0]]
    return []


ARM64_CPUTYPE = 0x0100000C


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ipa")
    ap.add_argument("--report", default=None)
    args = ap.parse_args()

    try:
        zf = zipfile.ZipFile(args.ipa)
    except Exception as e:
        fail("cannot open ipa: %s" % e)
        return finish(args.report)

    names = zf.namelist()
    info_entries = []
    for n in names:
        parts = n.split("/")
        if len(parts) == 3 and parts[0] == "Payload" and parts[1].endswith(".app") and parts[2] == "Info.plist":
            info_entries.append(n)
    if len(info_entries) != 1:
        fail("expected exactly one Payload/*.app/Info.plist, found %d" % len(info_entries))
        return finish(args.report)

    app_info_path = info_entries[0]
    app_prefix = "/".join(app_info_path.split("/")[:2]) + "/"
    app_name = app_prefix.split("/")[1]
    ok("found app bundle: %s" % app_name)

    info = plistlib.loads(zf.read(app_info_path))
    exec_name = info.get("CFBundleExecutable")
    bundle_id = info.get("CFBundleIdentifier", "")
    display_name = info.get("CFBundleDisplayName", "")
    short_ver = info.get("CFBundleShortVersionString", "?")
    if not exec_name:
        fail("Info.plist has no CFBundleExecutable")
        return finish(args.report)
    ok("bundle id=%s version=%s display=%s" % (bundle_id, short_ver, display_name))
    if not (bundle_id.startswith("com.tencent.xin") or bundle_id.startswith("com.tencent.qy.xin")):
        warn("unexpected bundle id (not com.tencent.xin*)")

    required = [
        app_prefix + "Frameworks/HBB.dylib",
        app_prefix + "Frameworks/sutuplus.dylib",
        app_prefix + "Frameworks/CydiaSubstrate.framework/CydiaSubstrate",
        app_prefix + "Frameworks/CydiaSubstrate.framework/Info.plist",
    ]
    for req in required:
        if req not in names:
            fail("missing " + req)
        elif zf.getinfo(req).file_size == 0:
            fail("empty file " + req)
        else:
            ok("present %s (%d bytes)" % (req[len(app_prefix):], zf.getinfo(req).file_size))

    for forbidden in (app_prefix + "PlugIns/", app_prefix + "Watch/"):
        if any(n.startswith(forbidden) for n in names):
            fail("forbidden directory present: " + forbidden)
        else:
            ok("no " + forbidden[len(app_prefix):].rstrip("/"))

    main_path = app_prefix + exec_name
    if main_path not in names:
        fail("main executable missing: " + main_path)
        return finish(args.report)
    main_bytes = zf.read(main_path)
    dylibs, err = parse_macho(main_bytes)
    if err:
        fail("cannot parse main executable: %s" % err)
    else:
        ok("parsed main executable (%d bytes), %d dylib deps" % (len(main_bytes), len(dylibs)))
        hbb_path = app_prefix + "Frameworks/HBB.dylib"
        pb_path = app_prefix + "Frameworks/ProtobufLite.framework/ProtobufLite"
        pb_deps = []
        if pb_path in names:
            pb_deps, _pb_err = parse_macho(zf.read(pb_path))
        if "@executable_path/Frameworks/WXModMenu.dylib" in dylibs:
            ok("main executable loads @executable_path/Frameworks/WXModMenu.dylib")
        elif hbb_path in names and "@rpath/HBB.dylib" in pb_deps and b"WXModMenu" in zf.read(hbb_path):
            ok("WXModMenu loads through ProtobufLite -> @rpath/HBB.dylib (HBB.dylib replaced)")
        else:
            fail("main neither loads WXModMenu nor does ProtobufLite load our HBB.dylib replacement")

    if app_prefix + "Frameworks/HBB.dylib" in names:
        dylib = zf.read(app_prefix + "Frameworks/HBB.dylib")
        deps, derr = parse_macho(dylib)
        if derr:
            fail("cannot parse WXModMenu.dylib: %s" % derr)
        else:
            ok("WXModMenu.dylib deps: " + ", ".join(deps))
            for need in ("Foundation.framework", "UIKit.framework"):
                if not any(need in d for d in deps):
                    fail("WXModMenu.dylib missing dependency " + need)
        for marker in (b"WXModMenu", b"viewWillAppear:", b"onRevokeMsg:", b"locationManager:didUpdateLocations:"):
            if marker not in dylib:
                fail("WXModMenu.dylib missing marker %r" % marker)
        ok("WXModMenu.dylib marker check done")

    if app_prefix + "Frameworks/sutuplus.dylib" in names:
        sutu = zf.read(app_prefix + "Frameworks/sutuplus.dylib")
        sdeps, serr = parse_macho(sutu)
        if serr:
            fail("cannot parse sutuplus.dylib: %s" % serr)
        elif any("CydiaSubstrate" in d for d in sdeps):
            ok("sutuplus.dylib links CydiaSubstrate: " + [d for d in sdeps if "CydiaSubstrate" in d][0])
        else:
            fail("sutuplus.dylib does not depend on CydiaSubstrate")
        if b"CarbyTheme" not in sutu:
            warn("sutuplus.dylib has no CarbyTheme marker (unexpected build?)")

    if app_prefix + "Frameworks/CydiaSubstrate.framework/CydiaSubstrate" in names:
        sub = zf.read(app_prefix + "Frameworks/CydiaSubstrate.framework/CydiaSubstrate")
        archs = macho_archs(sub)
        if ARM64_CPUTYPE in archs:
            ok("CydiaSubstrate contains arm64 slice (archs: %s)" % [hex(a) for a in archs])
        else:
            fail("CydiaSubstrate lacks arm64 slice (archs: %s)" % [hex(a) for a in archs])

    hard_markers = [
        b"CMessageMgr", b"CMessageWrap", b"onRevokeMsg:",
        b"GetMsg:n64SvrID:", b"isSenderFromMsgWrap:",
        b"AddLocalMsg:MsgWrap:fixTime:NewMsgArriveNotify:",
        b"CLLocationManager", b"MoreViewController", b"NewSettingViewController",
    ]
    soft_markers = [b"TencentLBSLocationManager", b"TencentLBSLocation",
                    b"TxLbsLocationManager", b"MMTableViewCell"]
    for m in hard_markers:
        if m not in main_bytes:
            fail("main executable lacks required symbol string %r" % m)
    for m in soft_markers:
        if m not in main_bytes:
            warn("main executable lacks optional symbol string %r" % m)
    ok("main executable symbol string scan done")

    print("\nSummary: %d passed, %d failed, %d warnings" % (len(PASSES), len(FAILS), len(WARNS)))
    return finish(args.report)


def finish(report_path):
    if report_path:
        lines = ["# WXModMenu IPA verification", ""]
        lines += ["- PASS: " + m for m in PASSES]
        lines += ["- FAIL: " + m for m in FAILS]
        lines += ["- WARN: " + m for m in WARNS]
        lines += ["", "Result: " + ("FAILED" if FAILS else "PASSED")]
        with open(report_path, "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
