# Design QA

- Source visual truth: `artifacts/design-qa/multi-code-reference.jpg`
- Implementation screenshot: `artifacts/design-qa/multi-code-ar-implementation.png`
- Side-by-side comparison: `artifacts/design-qa/multi-code-ar-comparison.png`
- Device and viewport: OPPO Find X8 Ultra (PKJ110), Android 16, 1440×3168 physical pixels, 360×792 logical dp, density 4
- State: frozen camera frame with three simultaneously detected QR codes
- Source pixels: 1440×3168
- Implementation pixels: 1440×3168
- Normalization: none; both captures use the same physical viewport

## Fidelity review

No actionable P0, P1, or P2 visual differences remain for the requested multi-code selection flow.

- Spatial mapping: every decoded QR receives a polygon mapped through the same centered `BoxFit.cover` crop used by the frozen camera image.
- Identification: each target has a compact destination label (`Chrome`, `支付宝`, or `微信`) directly adjacent to its QR code. User-requested numeric badges are removed.
- Selection: both the outlined QR body and its label are tappable. The frozen frame prevents targets moving while a choice is made.
- Visual hierarchy: a restrained dark scrim keeps the camera context visible; destination colors separate targets without copying the source's green arrow treatment.
- Collision handling: adjacent labels are vertically staggered and constrained to the viewport edge.
- Recovery: the top-left `重新扫描` action dismisses the frozen state; the bottom hint explains the interaction without obscuring the detected region.

## Intentional differences from the reference

- Replaced identical green arrows with labeled, destination-colored capsules so the user knows where each code will open before tapping.
- Added colored QR outlines and translucent fills to make each label-to-code relationship explicit.
- Kept the app's existing coral, near-black, rounded visual language instead of reproducing WeChat's scan UI.

## Interaction verification

- Multiple unique results in one frame freeze scanning and retain up to four choices.
- Selecting a target routes through the existing WeChat, Alipay, or Chrome launcher logic.
- Cancelling clears frozen capture geometry and resumes the selected camera lens.
- Single-code scans retain their existing automatic-open behavior.

## Comparison history

- First device capture: geometry and destination colors passed; the Chrome label truncated and numeric badges added unnecessary visual weight.
- Final device capture: widened labels, removed all numeric badges, and confirmed complete labels with no overlap or clipping.

final result: passed
