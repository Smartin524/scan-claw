# Design QA

- Source visual truth: `artifacts/design-qa/source-annotated.png`
- Implementation screenshot: `artifacts/design-qa/implementation.png`
- Full comparison: `artifacts/design-qa/comparison.png`
- Focused controls comparison: `artifacts/design-qa/controls-comparison.png`
- Device and viewport: OPPO Find X8 Ultra (PKJ110), Android 16, 1440×3168 physical pixels, 360×792 logical dp, density 4
- State: scanner active, automatic lens selected, torch off, no previous scan result
- Source pixels: 796×1638
- Implementation pixels: 1440×3168
- Normalization: implementation scaled proportionally to 744×1638 and placed beside the 796×1638 source for visual comparison

## Findings

No actionable P0, P1, or P2 differences remain for the requested edit.

- Fonts and typography: the two marked instruction lines and the marked brand lockup are removed. Remaining labels use the Android system font at a consistent 15sp/700 weight; `x3` and `x6` have equal optical weight.
- Spacing and layout rhythm: the four controls are each 52dp square with 4dp gaps, centered in one 62dp-high capsule. The torch no longer creates a second text row, so all controls share one baseline and one vertical center.
- Colors and visual tokens: the selected state retains the existing coral `#FF6B4A`; the container uses a restrained translucent near-black surface, subtle white border, and soft shadow.
- Image quality and assets: no raster or custom image assets are required. The flashlight uses Flutter's Material icon and remains sharp at device density.
- Copy and content: `扫码虾`, `对准二维码`, `识别后自动用 Chrome 打开`, and `补光` are removed from the visible screen as annotated. Lens labels are now `自动`, `x3`, and `x6`.

Acceptable state difference: the copy action remains intentionally hidden until a scan result exists. Camera exposure differs because the source and implementation were captured in different physical environments.

## Full-view comparison evidence

The final capture preserves the scanner frame and overall camera composition while removing the two red-marked content groups. The new control capsule is centered near the bottom safe area and no longer has the uneven label below the torch.

## Focused-region comparison evidence

The focused controls comparison confirms equal 52dp control boxes, equal corner treatment, a single baseline, and distinct functional labels for both telephoto cameras.

## Interaction verification

- Torch button toggles without a visible text label.
- `自动` opens logical Camera ID 0.
- `x3` opens Camera ID 4 on Find X8 Ultra.
- `x6` opens Camera ID 5 on Find X8 Ultra.
- Returning from Chrome restores the selected camera mode.

## Comparison history

- Initial comparison: no P0/P1/P2 visual issues after implementation. No corrective visual iteration was required.

## Follow-up polish

No blocking polish remains. A future optional refinement could animate the selected coral circle between lens buttons.

final result: passed
