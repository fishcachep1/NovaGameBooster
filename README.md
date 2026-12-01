# NOVA GAME BOOSTER — iOS source project

Target device: iPhone XS (A12 Bionic)  
Minimum deployment target: iOS 15.0 (intended to run on iOS 18.x)  
UI: SwiftUI, Vietnamese

## What this app actually does
- Reads iOS thermal state, battery percentage/state, and Low Power Mode status.
- Runs an HTTPS connection timing check (this is an application-level connection test, not ICMP ping).
- Provides a pre-game checklist and practical settings guidance.
- Does not claim to overclock CPU/GPU, clear iOS RAM, kill other apps, control the fan, or override thermal limits. iOS does not expose those controls to ordinary third-party apps.

## Build on macOS
1. Install Xcode with the iOS SDK.
2. Open `NovaGameBooster.xcodeproj` in Xcode.
3. Select the `NovaGameBooster` target and set your own Bundle Identifier.
4. For an unsigned build, use the included script:
   ```bash
   chmod +x Scripts/build-unsigned-ipa.sh
   ./Scripts/build-unsigned-ipa.sh
   ```
5. The script creates `build/NovaGameBooster-unsigned.ipa`. Sign it with your preferred signing workflow.

## Signing notes
An unsigned IPA is not installable until signed with a certificate and a matching provisioning profile. For device installation, the profile must include the iPhone XS UDID (depending on signing method). Never share your private signing certificate or password.

## Project details
- No third-party packages.
- No private APIs.
- No jailbreak requirement.
- No analytics or account login.
