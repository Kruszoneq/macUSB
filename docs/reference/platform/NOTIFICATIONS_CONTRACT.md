# Notifications Contract

## Permission and Trigger Policy

- Notification permission prompting remains user-initiated from menu when state is not determined.
- Delivery depends on both system authorization and app policy.
- Completion notifications remain gated by app active/inactive state rules.

## Current Runtime Behavior

- Notification state/toggle are managed centrally.
- `Options → Show Notifications` is a checkmark toggle with a constant name. The checkmark shows the effective state: it appears only when both system authorization and the app setting allow notifications.
- Turning it on without a system decision presents the in-app prompt and then the system request; declining either one leaves it unchecked. Turning it off is immediate and requires no alert.
- Denied/blocked states route users to system settings and leave the toggle unchecked.
- Completion notifications fire only when inactive and policy allows.

## Logging and Diagnostics

The notification permission manager and completion-notification path do not currently emit notification-specific diagnostic lines. Permission state transitions, policy-level allow/deny decisions, and completion-notification attempts are therefore not recorded in the exported app log.

## USB interruption

A physical or identity loss during a monitored attempt requests one notification if the app is inactive and existing permission and app policy allow it. The attempt UUID identifies delivery. The result screen skips its ordinary notification in this case. Transport loss alone does not report a drive disconnection. Post-success removal only changes eject availability.

## Update Trigger

Update when permission flow, gating rules, or notification policy changes.
