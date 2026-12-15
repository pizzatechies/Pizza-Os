# Pizza Technologies OS for phones (Android)

## Recommended route: Android Enterprise + OEM branding

A from-scratch Android ROM has to be built, signed and security-patched every month
for each phone model you ship. Over 1 million devices that means a full Android team.
Most companies get the same result this way:

1. **Choose one or two phone models** and buy through a partner that supports
   **Android Enterprise zero-touch enrolment**.
2. **Brand the phone at the OEM level.** For example, Samsung **Knox Configure** sets a
   custom boot animation (reuse `package/.../plymouth/themes/pizzatech/pizza-*.png`), the
   wallpaper, lock-screen text, preloaded apps and a locked-down settings menu. Other OEMs
   offer similar programmes.
3. **Manage everything with an MDM** (Intune, Google Endpoint Management, Hexnode,
   Scalefusion):
   - Company-owned phones run in **fully managed** mode. Personal phones get a
     **work profile**.
   - Enforce encryption, a strong PIN or biometrics, and the latest security patch level.
   - Allow only approved apps from managed Google Play, and block sideloading.
   - Turn on VPN-always-on, Play Protect and remote lock/wipe.
4. **Optional Pizza Tech launcher app.** A branded home-screen app (kiosk-style) that
   staff see when they unlock the phone.

## Advanced route: custom AOSP build

Pick this only if you have (or will hire) an Android platform team and a hardware partner:

- Base it on AOSP or GrapheneOS (strong hardening, but Pixel-only).
- Put the boot animation in `bootanimation.zip` (`desc.txt` + `part0/` PNG frames) and the
  branding in a vendor overlay.
- You must re-sign and ship **monthly** Android security patches, keep verified boot
  locked with your own keys, and get Google Mobile Services licensing if you need the
  Play Store.

## Next step

Tell Claude which phone models and which MDM you'll use. It can then write the MDM
policy set, the branding pack and the boot animation in that OEM's format.
