## Summary

<!-- What does this change and why? -->

## New or changed components

- [ ] New components are declared with `define_component` (typed props) or `define_bag_component` (prop-bag) in `UiKitAuthoring` / `UiKitComponents` — see `COMPONENT_AUTHORING_SPEC.md` §4.
- [ ] The component name is in the catalog (`UiKitSpec`) for built-ins, or namespaced `<ns>:<Name>` for third parties (§3.5).
- [ ] Exposed once: a prefix-free thin function in `UiKitComponents` (no `kit_` prefix, no new function in the frozen `UiKit` / `UiKitBase`).
- [ ] Skin part keys used by the component are in the SkinCore required list (`check_skin` green).
- [ ] `./scripts/ci.sh` passes (includes the single-definition and kernel import gates).
