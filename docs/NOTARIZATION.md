# Signing & notarization path (not yet done — v1 is ad-hoc)

Current state: `scripts/bundle.sh` ad-hoc signs (`codesign -s -`).
Works on your own Macs. Gatekeeper flags it once on first launch from
Finder (`xattr -d com.apple.quarantine TagOut.app` skips the dialog);
running from your own build directory never prompts.

To ship to anyone else you need a paid Apple Developer account
($99/yr) and then, in order:

1. `codesign --sign "Developer ID Application: <Team>"` ( hardened runtime)
2. `xcrun notarytool submit TagOut.zip --wait` (upload, wait for pass)
3. `xcrun stapler staple TagOut.app`
4. Verify: `spctl -a -vv TagOut.app` should say accepted, and a fresh
   download must launch with no Gatekeeper warning.

Also required before that step: real version numbers in Info.plist,
a privacy-string audit (we already declare the notification string),
and the hardened-runtime entitlements file committed next to the bundle
script (none needed yet — no JIT, no unsigned libs).
