## Clear Isle 1.3

The six Layer backgrounds were generated from the 1.2 lighthouse, balloon and windmill illustrations with OpenAI image generation. They omit the moving objects. Envelope.png is the isolated canopy and Reef.png is the underwater panorama. SwiftUI Canvas renders the rigging, basket, sails, wake, windmill blades, wildlife, and lighting. Original plates remain in the source tree.

## Clear Isle 1.2

The full-window landscapes and dock artwork were generated with OpenAI image generation for this project. The selected concept is a sunlit Japanese coastal panorama, with clear space for live storage figures at the left and a white lighthouse on the right. SwiftUI provides the controls, tooltips, charts, and animated effects.

- `CoastDay` and `CoastNight` are the lighthouse scenes. The boat and tide station are additional navigation targets.
- `Compass`, `Harbor`, `Balloon`, `Windmill`, and `Observatory` each have a matching `Night` variant. The landscape compositions keep the interactive object on the right in both lighting conditions.
- The six transparent `Dock*.png` assets represent the radar, compass, stacked layers, package, terminal, and pulse monitor.

## Earlier header artwork and app icon

`Island.png` — generated with OpenAI image_gen for the storage overview in 清屿.

Use case: illustration-story. Create ONE extra-wide panoramic full-bleed 3.6:1 landscape illustration, a header background artwork for a refined native Mac utility called Clear Isle. ARTWORK ONLY, no text, no UI, no graphic symbols, no numbers or watermark. A dreamy and bright, exceptionally clean Japanese summer coastal illustration. Delicate, precisely crafted layered flat shapes, sophisticated contemporary minimalist travel poster with atmospheric soft gradients, very slight fine painterly gouache textures, no dark outlines. Main focus at 76 percent across the frame: a striking slender WHITE lighthouse with a CORAL red lantern roof and teal balcony rail, on a lush little rocky green island with a tiny white cottage with a red roof, pine trees in dark and sea green, sunlit peach rocks at the coast. An expanse of sparkling shallow turquoise sea, little broken white highlights. A tiny white sailboat to the left of the island, two or three tiny flying seabirds. Very distant misty blue teal mountains gently receding on the far right, delicate billowing white clouds in luminous pastel pale blue sky. Calm fresh sea breeze mood. The full height of lighthouse and island from tip to waterline is 69 percent of picture height, allow sky room above lighthouse and a strip of water below. Strict asymmetrical composition: keep all subject matter between 50% and 98% of width, most importantly lighthouse around 76%. ENTIRE LEFT HALF blank bright very pale mint ice-blue airy sky merging into sea as pale near-white mist, no objects on left half whatsoever, no border. Color palette of soft aqua, teal, turquoise, sage with tiny bright coral accent. Very horizontal, beautiful and inviting, no frame.

`Night.png` — night variant edited from `Island.png` with OpenAI image_gen.

Use case: lighting-weather. Make a beautiful night mode variant of this exact coastal header illustration. Keep the entire wide panoramic 3:1 full-bleed composition intact, all the geometry, the lighthouse, tiny cottage, rocks, pine trees, sailboat, clouds and all their SIZES and positions. The left half stays smooth very dark midnight blue, very empty for future content. Change only light and mood. It is now a dreamy starry indigo night, luminous teal moonlight silhouetting the coastal forms, a little pale cream-white crescent moon towards the upper right over the distant peaks, delicate stars in the right half, calm dark turquoise sea, tranquil low-key clouds and deep navy sky. The lighthouse lamp and cottage window shine warm golden yellow, thin restrained reflected sparkles of gold, mint and silver on water. Restrained, sophisticated, magical but not busy, illustrated Japanese summer coastal travel poster. Keep the lighthouse easy to see. No text, no UI, no graphic symbols or borders.

`AppIcon.png` — drawn by `Scripts/DrawIcon.swift` with AppKit.
