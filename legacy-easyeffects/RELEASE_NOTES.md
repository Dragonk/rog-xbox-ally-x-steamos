# ROG Ally Audio 0.1.12

Metadata-only release. The audio runtime and the plugin behaviour are unchanged
from 0.1.11.

- `package.json` inside the release ZIP now declares the canonical repository:
  `Dragonk/rog-xbox-ally-x-steamos`, directory `legacy-easyeffects`.
  DeckyHub matches an installed plugin by this field, so a copy installed from
  this release is recognised and can be updated.
- The plugin thumbnail now points at the monorepo, and the asset is included
  again after the tree split.
- Install this release over 0.1.11 to replace the old repository declaration in
  the installed copy.

This directory is still the legacy EasyEffects variant. New setups should use
`dsp-lite` instead.

Target hardware remains ASUS ROG Xbox Ally X RC73XA.
