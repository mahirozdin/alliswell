import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:markdown_forge/markdown_forge.dart';

import '../core/app_version.dart';
import '../core/date_format.dart';
import '../core/date_input.dart';
import '../core/firebase/usage_providers.dart';
import '../core/persisted_prefs.dart';
import '../core/server_url.dart' show prettyServerUrl;
import '../features/ai/ui/ai_settings_card.dart';
import '../features/ai/ui/mcp_connector_card.dart';
import '../features/api_keys/ui/api_docs_row.dart';
import '../features/auth/providers.dart';
import '../features/auth/ui/sign_out.dart';
import '../features/calendar/apple/apple_calendar_card.dart';
import '../features/devices/devices_screen.dart' show DevicesSettingsRow;
import '../features/files/providers.dart' show myStorageProvider;
import '../features/files/ui/storage_meter.dart';
import '../features/integrations/ui/caldav_calendar_card.dart';
import '../features/integrations/ui/google_calendar_card.dart';
import '../features/workspaces/workspaces.dart';
import '../features/notes/providers.dart' show noteSourceStylingChoiceProvider;
import '../features/onboarding/tour.dart';
import '../features/settings/account_deletion.dart';
import '../features/settings/account_locale.dart';
import '../features/quick_access/ui/quick_access_bubble.dart';
import '../features/quick_access/ui/quick_access_row.dart';
import '../features/settings/server_url_sheet.dart';
import '../features/widgets/widget_bridge.dart' show widgetsSupportedPlatform;
import '../features/ee/providers.dart' show canProvider, eeFeatureProvider;
import '../features/ee/team_admin_providers.dart';
import '../features/ee/team_origin.dart';
import '../features/ee/ui/notification_badge.dart';
import '../features/ee/units_providers.dart';
import '../i18n/i18n.dart';
import '../notifications/alarm_fix_sheet.dart';
import '../notifications/alarm_log.dart';
import '../notifications/gateway.dart';
import '../notifications/providers.dart';
import '../theme/tokens.dart';
import '../widgets/status_views.dart';
import '../features/ee/assignments_providers.dart';
import '../widgets/route_leading.dart';
import '../widgets/word_safe_text.dart';

/// Settings, as an index (OPH-260, DESIGN §32).
///
/// It used to be one card of fourteen tiles followed by four loose ones —
/// nineteen rows in a single column, ordered by the epic that added them
/// rather than by what anyone was looking for. Now the root names five places
/// and gets out of the way; every row still exists, with the same key and the
/// same string, one level down (S2's mapping is the proof, and a test counts
/// them so a re-home can never quietly drop one).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider).value;
    final scheme = Theme.of(context).colorScheme;
    // EE-290: a team-administration row is drawn only for the team's OWNER or
    // ADMIN, on the team's own address — the owner's call, and the same door
    // the Team group above uses. The rows behind it answer only on that host.
    //
    // EE-282 asked for the entitlement first, which fixed the plain instance
    // and left the licensed one open: `canProvider` answers true for a
    // workspace nothing governs — the right default for a button INSIDE a team
    // screen, and the wrong one for a door on the root. Somebody with only a
    // personal workspace on a licensed instance (and a member whose personal
    // workspace happens to be the first one asked about) saw every one of
    // these rows, over screens that could only answer 404. The role now
    // decides whether the row exists; the verb only narrows it, so an admin
    // whose role was trimmed meets no door they cannot open.
    final teamAdmin = ref.watch(eeTeamAdminProvider);
    bool may(String permission) =>
        teamAdmin && ref.watch(canProvider(permission));
    // Anyone whose workspace has a roster — the replica's own data, so it is
    // right offline and simply absent on a plain build (EE-068's gate).
    //
    // OPH-356 (UI-AUDIT #7): and only where the team answers. On the
    // service's own address every one of these rows opened a screen that
    // could only say 404 — "you have not asked for anything", "you may not" —
    // so they give way to ONE row that says where the team is.
    final addressRequired = ref.watch(eeTeamAddressRequiredProvider);
    final inTeam =
        !addressRequired &&
        (ref.watch(workspaceRosterProvider).value?.isNotEmpty ?? false);
    final teamHint = ref.watch(eeTeamAddressHintProvider);
    return _SettingsPage(
      title: 'settings.title'.tr(),
      children: [
        Card(
          child: Column(
            children: [
              // S1: the account is the one row that is also a destination —
              // it names who you are and opens where that is changed.
              ListTile(
                key: const Key('settings-group-account'),
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(
                    Icons.person_outline,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                // OPH-400 (R-09): at AX3 the address wraps at "@" and ".",
                // and no word is cut in two.
                title: AwWordSafeText(
                  session?.user.displayName ?? 'settings.account'.tr(),
                ),
                subtitle: _AccountAddress(session?.user.email),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/settings/account'),
              ),
              // OPH-499: the storage meter, under who you are — the phone's
              // place for it, since a phone has no rail (ADR-0073 §5). Draws
              // nothing (and no divider) on a server without a ceiling.
              const _StorageMeterRow(),
              const Divider(indent: AwSpace.x4, endIndent: AwSpace.x4),
              // S1: each group says what is inside it, so nobody has to open
              // one to find out.
              _GroupRow(
                keyName: 'settings-group-general',
                icon: Icons.tune_outlined,
                titleKey: 'settings.group.general',
                // OPH-337: the map names the widget section only where the
                // page has one — a subtitle promising a row that is not there
                // is the one thing S1's map must not do.
                subtitleKey: widgetsSupportedPlatform
                    ? 'settings.group.generalSubWidget'
                    : 'settings.group.generalSub',
                path: '/settings/general',
              ),
              // EE-290: the map names what the page holds. It promised a
              // "centre" to everyone — the team's notification centre, which
              // lives in its own row below and only in a team.
              _GroupRow(
                keyName: 'settings-group-notifications',
                icon: Icons.notifications_active_outlined,
                titleKey: 'settings.group.notifications',
                subtitleKey: 'settings.group.notificationsSub',
                path: '/settings/notifications',
              ),
              _GroupRow(
                keyName: 'settings-group-integrations',
                icon: Icons.hub_outlined,
                titleKey: 'settings.group.integrations',
                subtitleKey: 'settings.group.integrationsSub',
                path: '/settings/integrations',
              ),
              // OPH-292 (DESIGN §32 S2, amended): the API stopped being an
              // "integration" the moment it grew public documentation and a
              // Postman collection. An integration is something this app
              // talks TO; this is a surface other software is written
              // AGAINST, and the person looking for it is looking for their
              // own keys, not for Google Calendar.
              _GroupRow(
                keyName: 'settings-group-developer',
                icon: Icons.terminal_outlined,
                titleKey: 'settings.group.developer',
                subtitleKey: 'settings.group.developerSub',
                path: '/settings/developer',
              ),
              _GroupRow(
                keyName: 'settings-group-data',
                icon: Icons.inventory_2_outlined,
                titleKey: 'settings.group.data',
                subtitleKey: 'settings.group.dataSub',
                path: '/settings/data',
              ),
              if (addressRequired)
                ListTile(
                  key: const Key('settings-team-address-required'),
                  leading: const Icon(Icons.domain_outlined),
                  title: Text('ee.teamAddress.requiredTitle'.tr()),
                  subtitle: Text(
                    teamHint?.origin == null
                        ? 'ee.teamAddress.settingsRowBody'.tr()
                        : 'ee.teamAddress.settingsRowHint'.tr(
                            args: {
                              'team': teamHint!.name,
                              'host': prettyServerUrl(teamHint.origin!),
                            },
                          ),
                  ),
                  trailing: const Icon(Icons.swap_horiz),
                  onTap: teamHint?.origin == null
                      ? () => showServerUrlSheet(context)
                      : () => switchToTeamOrigin(
                          ProviderScope.containerOf(context, listen: false),
                          teamHint!.origin!,
                          router: GoRouter.of(context),
                        ),
                ),
              // EE-042: present only where there is a team AND the caller
              // runs it. Both halves matter — the entitlement decides whether
              // the capability exists, the role decides whether this person
              // has anything to do there. A member who sees an admin group
              // and meets a 403 behind it has been told a small lie by their
              // own app.
              if (ref.watch(eeTeamAdminProvider))
                _GroupRow(
                  keyName: 'settings-group-team',
                  icon: Icons.groups_outlined,
                  titleKey: 'settings.group.team',
                  subtitleKey: 'settings.group.teamSub',
                  path: '/settings/team',
                ),
              // EE-057: a delegated unit manager is an ordinary member
              // everywhere else, so the Team group above never opens for them
              // — and the units they run would be unreachable. Their own row,
              // shown only when they are NOT an admin: an admin already has
              // the same destination inside the group, and two doors to one
              // room is a list that reads as a mistake.
              if (!ref.watch(eeTeamAdminProvider) &&
                  ref.watch(eeUnitsVisibleProvider))
                _GroupRow(
                  keyName: 'settings-group-units',
                  icon: Icons.apartment_outlined,
                  titleKey: 'settings.group.units',
                  subtitleKey: 'settings.group.unitsSub',
                  path: '/settings/team/units',
                ),
              // EE-087: "my requests". Shown to anyone whose workspace has a
              // roster — asking for something is the least privileged act in
              // the product, and the person most likely to want this list is
              // the one with the fewest other team rows.
              if (inTeam)
                _GroupRow(
                  keyName: 'settings-group-my-tickets',
                  icon: Icons.help_outline,
                  titleKey: 'settings.group.myTickets',
                  subtitleKey: 'settings.group.myTicketsSub',
                  path: '/settings/team/my-tickets',
                ),
              // EE-236: absences, and who is on call because of them. The
              // same door as "my requests" and for the same reason: saying
              // "I am away" is anybody's act, and the rota must hear it.
              if (inTeam)
                _GroupRow(
                  keyName: 'settings-group-absences',
                  icon: Icons.event_busy_outlined,
                  titleKey: 'settings.group.absences',
                  subtitleKey: 'settings.group.absencesSub',
                  path: '/settings/team/absences',
                ),
              // EE-082: the service catalogue. `services.manage` is a plain
              // role verb, so `canProvider` is honest here — unlike the units
              // row above, which had to ask the server because a delegated
              // manager holds no role that says so.
              //
              // EE-290: this row and every one below it through the audit log
              // are the team's ADMINISTRATION, and the owner decided they
              // belong to its owner and admins alone (`may` above). A custom
              // role that is granted one of these verbs keeps it on the server
              // and gets no door here. They stay on the root rather than
              // inside the Team group so that each keeps its own key and its
              // own address (S2: a re-home is its own task).
              if (may('services.manage'))
                _GroupRow(
                  keyName: 'settings-group-services',
                  icon: Icons.support_agent_outlined,
                  titleKey: 'settings.group.services',
                  subtitleKey: 'settings.group.servicesSub',
                  path: '/settings/team/services',
                ),
              // EE-099: SLA policies, calendars and monitors. Gated on the
              // verb itself — `sla.manage` is a plain role-based permission,
              // so `canProvider` is the honest gate and an admin who lacks it
              // sees no door rather than a forbidden one.
              if (may('sla.manage'))
                _GroupRow(
                  keyName: 'settings-group-sla',
                  icon: Icons.gavel_outlined,
                  titleKey: 'settings.group.sla',
                  subtitleKey: 'settings.group.slaSub',
                  path: '/settings/team/sla',
                ),
              // EE-308 (OPH-379): automation and routing rules. The SLA row's
              // gate — the same verb guards both engines' doors.
              if (may('sla.manage'))
                _GroupRow(
                  keyName: 'settings-group-rules',
                  icon: Icons.rule_outlined,
                  titleKey: 'settings.group.rules',
                  subtitleKey: 'settings.group.rulesSub',
                  path: '/settings/team/rules',
                ),
              // EE-106: the public request links. Same gate shape as the SLA
              // row above — `portal.manage_links` is a plain role permission,
              // so an admin who lacks it sees no door rather than a forbidden
              // one.
              if (may('portal.manage_links'))
                _GroupRow(
                  keyName: 'settings-group-portal',
                  icon: Icons.add_link,
                  titleKey: 'settings.group.portal',
                  subtitleKey: 'settings.group.portalSub',
                  path: '/settings/team/portal',
                ),
              // OPH-360 (UI-AUDIT #18): the companies and their people. A
              // plain role verb, the same gate shape as the rows above.
              if (may('customers.manage'))
                _GroupRow(
                  keyName: 'settings-group-customers',
                  icon: Icons.business_outlined,
                  titleKey: 'settings.group.customers',
                  subtitleKey: 'settings.group.customersSub',
                  path: '/settings/team/customers',
                ),
              // EE-111: the team's AI keys and the personal-key policy. Same
              // gate shape as the two rows above — a permission, not an
              // entitlement, so the door is absent rather than forbidden.
              if (may('team.manage_ai_keys'))
                _GroupRow(
                  keyName: 'settings-group-team-ai',
                  icon: Icons.vpn_key_outlined,
                  titleKey: 'settings.group.teamAi',
                  subtitleKey: 'settings.group.teamAiSub',
                  path: '/settings/team/ai-keys',
                ),
              // OPH-287: the team's identity sources. Same gate shape as the
              // rows above — a permission, not an entitlement, so the door is
              // absent rather than forbidden for somebody who cannot use it.
              // EE-290: and only where the directory is licensed — the screen's
              // own providers ask for it, and without it every endpoint behind
              // this row answers 404.
              if (may('team.manage_identity') &&
                  ref.watch(eeFeatureProvider('directory')))
                _GroupRow(
                  keyName: 'settings-group-team-identity',
                  icon: Icons.account_tree_outlined,
                  titleKey: 'settings.group.teamIdentity',
                  subtitleKey: 'settings.group.teamIdentitySub',
                  path: '/settings/team/identity',
                ),
              // OPH-290: the team's own mail relay, gated the same way. Until
              // this existed every team's notifications left through the
              // operator's server; now a team that has not filled this in
              // sends nothing, so the row has to be findable.
              if (may('team.manage_mail'))
                _GroupRow(
                  keyName: 'settings-group-team-mail',
                  icon: Icons.outgoing_mail,
                  titleKey: 'ee.mail.settingsRow',
                  subtitleKey: 'ee.mail.settingsRowHint',
                  path: '/settings/team/mail',
                ),
              // EE-176: the team's outgoing endpoints, gated by its own verb.
              // Beside the mail relay on purpose — both answer "where does
              // what happens here end up", one for people and one for the
              // systems a company already runs.
              if (may('webhooks.manage'))
                _GroupRow(
                  keyName: 'settings-group-team-webhooks',
                  icon: Icons.webhook_outlined,
                  titleKey: 'ee.webhooks.settingsRow',
                  subtitleKey: 'ee.webhooks.settingsRowHint',
                  path: '/settings/team/webhooks',
                ),
              // EE-294: Approvals left Settings for the navigation — the rail
              // under Requests, Quick Access on a phone — and it is drawn for
              // whoever has approval authority, not for the team's admins
              // (`approvals_entry.dart`). It was work filed as administration.
              // EE-271: the team's audit log (EE-130), which had a screen and
              // no route. Behind the verb that reads it — the server's own
              // gate — and, like the rows above, only where teams exist.
              if (may('team.view_audit'))
                _GroupRow(
                  keyName: 'settings-group-team-audit',
                  icon: Icons.manage_search_outlined,
                  titleKey: 'settings.group.teamAudit',
                  subtitleKey: 'settings.group.teamAuditSub',
                  path: '/settings/team/audit',
                ),
              // EE-077: the notification centre and its preferences. Gated
              // the same way the assignments row is — by the REPLICA's own
              // roster — so it is right offline and simply absent on a plain
              // build, with no entitlement check to get wrong.
              //
              // EE-271: its own key and its own name. It used to borrow the
              // device group's — the same key, "Notifications", "Centre and
              // preferences" — so a person in a team saw two identical rows
              // going to two different places, and a test could not tell them
              // apart. This one is what OTHER PEOPLE did; the device group
              // above is what this phone rings for.
              if (inTeam)
                _GroupRow(
                  keyName: 'settings-group-team-notifications',
                  icon: Icons.forum_outlined,
                  titleKey: 'settings.group.teamNotifications',
                  subtitleKey: 'settings.group.teamNotificationsSub',
                  path: '/notifications',
                  trailing: const AwNotificationBadge(),
                ),
              // EE-271: the unit's meetings (EE-115's screen had a route and
              // no door). Anyone in a team, where the instance has meetings.
              if (inTeam && ref.watch(eeFeatureProvider('meetings')))
                _GroupRow(
                  keyName: 'settings-group-meetings',
                  icon: Icons.record_voice_over_outlined,
                  titleKey: 'settings.group.meetings',
                  subtitleKey: 'settings.group.meetingsSub',
                  path: '/meetings',
                ),
              // Kept on the root, and kept a dialog: it is one screenful of
              // facts, not a place with settings in it.
              AboutListTile(
                icon: const Icon(Icons.info_outline),
                applicationName: 'AllisWell',
                // Read from the bundle, not retyped — a hardcoded string here
                // silently lied about the version for three releases.
                applicationVersion: ref.watch(appVersionProvider),
                aboutBoxChildren: [
                  Text('settings.aboutBody'.tr()),
                  const _UsageStatsRow(),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AwSpace.x3),
        // S4: the one action people arrive stressed for does not get buried.
        Card(
          child: ListTile(
            leading: Icon(Icons.logout, color: scheme.error),
            title: Text(
              'settings.signOut'.tr(),
              style: TextStyle(
                color: scheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
            // Router redirect drops the user on /login once state clears.
            // Asks first when unsent changes would be deleted (OPH-355).
            onTap: () => signOutWithConfirm(context, ref),
          ),
        ),
      ],
    );
  }
}

/// The storage meter plus the divider above it, both only when there is a
/// ceiling to show (OPH-499).
class _StorageMeterRow extends ConsumerWidget {
  const _StorageMeterRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storage = ref.watch(myStorageProvider).value;
    if (storage?.quotaBytes == null) return const SizedBox.shrink();
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(indent: AwSpace.x4, endIndent: AwSpace.x4),
        AwStorageMeter(placement: AwStorageMeterPlacement.settings),
      ],
    );
  }
}

/// The signed-in address under the name, breakable at "@" and "." so a large
/// text size never cuts it mid-word (OPH-400 / R-09).
class _AccountAddress extends StatelessWidget {
  const _AccountAddress(this.email);

  final String? email;

  @override
  Widget build(BuildContext context) {
    final address = email;
    if (address == null) return AwWordSafeText('settings.notSignedIn'.tr());
    return AwWordSafeText(awBreakableAddress(address), semanticsLabel: address);
  }
}

/// One row of the index: icon, name, and what it holds.
/// "Usage statistics" (OPH-508, DESIGN §32 S2): the About box's one switch,
/// there only where the build has Analytics to switch.
class _UsageStatsRow extends ConsumerWidget {
  const _UsageStatsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(usageStatsSwitchProvider);
    if (enabled == null) return const SizedBox.shrink();
    return SwitchListTile(
      key: const Key('settings-usage-stats'),
      contentPadding: EdgeInsets.zero,
      title: Text('settings.usageStats'.tr()),
      subtitle: Text('settings.usageStatsSub'.tr()),
      value: enabled,
      onChanged: ref.read(usageStatsSwitchProvider.notifier).set,
    );
  }
}

class _GroupRow extends StatelessWidget {
  const _GroupRow({
    required this.keyName,
    required this.icon,
    required this.titleKey,
    required this.subtitleKey,
    required this.path,
    this.trailing,
  });

  final String keyName;
  final IconData icon;
  final String titleKey;
  final String subtitleKey;
  final String path;

  /// Shown BEFORE the chevron, for a row that carries live state — the unread
  /// badge (EE-077) is the only one so far. The chevron stays: it is what says
  /// "this goes somewhere", and a badge is not a replacement for that.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
    key: Key(keyName),
    leading: Icon(icon),
    // OPH-400 (R-09): wraps between words, never inside one, at AX3.
    title: AwWordSafeText(titleKey.tr()),
    subtitle: AwWordSafeText(subtitleKey.tr()),
    trailing: trailing == null
        ? const Icon(Icons.chevron_right)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [trailing!, const Icon(Icons.chevron_right)],
          ),
    onTap: () => context.push(path),
  );
}

/// The shape every settings surface shares (S6): one readable column, the same
/// paddings, the same card. Extracted so five new pages could not each invent
/// their own.
class _SettingsPage extends StatelessWidget {
  const _SettingsPage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(leading: awRouteLeading(context), title: Text(title)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: awListPadding(context, top: AwSpace.x2),
          children: children,
        ),
      ),
    ),
  );
}

/// Hesap: who you are, which server, and the way out (§32 S2).
class SettingsAccountScreen extends ConsumerWidget {
  const SettingsAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider).value;
    final scheme = Theme.of(context).colorScheme;
    return _SettingsPage(
      title: 'settings.group.account'.tr(),
      children: [
        Card(
          child: Column(
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(
                    Icons.person_outline,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                // OPH-400 (R-09): at AX3 the address wraps at "@" and ".",
                // and no word is cut in two.
                title: AwWordSafeText(
                  session?.user.displayName ?? 'settings.account'.tr(),
                ),
                subtitle: _AccountAddress(session?.user.email),
              ),
              const Divider(indent: AwSpace.x4, endIndent: AwSpace.x4),
              // Self-hosting: the address is a setting, not a fact — changing
              // it signs the user out (tokens belong to the server that
              // issued them).
              const ServerUrlTile(),
              // OPH-448: the devices signed in to this account. Their home is
              // Notifications & alarms; this is only a door to it.
              ListTile(
                key: const Key('settings-account-devices'),
                leading: const Icon(Icons.devices_outlined),
                title: Text('settings.devices.title'.tr()),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/settings/devices'),
              ),
            ],
          ),
        ),
        const SizedBox(height: AwSpace.x3),
        // Deleting the account must be reachable from inside the app
        // (App Store 5.1.1(v) / Google Play) — and reversible while the grace
        // period lasts.
        const _DeleteAccountCard(),
      ],
    );
  }
}

/// Genel: the choices that shape everyday use (§32 S2).
class SettingsGeneralScreen extends ConsumerWidget {
  const SettingsGeneralScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final format = ref.watch(dateFormatProvider);
    final (hour, minute) = parseTaskTime(ref.watch(defaultTaskTimeProvider));
    final current = TimeOfDay(hour: hour, minute: minute);
    return _SettingsPage(
      title: 'settings.group.general'.tr(),
      children: [
        Card(
          child: Column(
            children: [
              // OPH-121: language override. Following the device shows the
              // "System default" subtitle; an explicit pick shows its endonym.
              // Changing it rebuilds the whole app (app.dart).
              ListTile(
                key: const Key('settings-language'),
                leading: const Icon(Icons.language_outlined),
                title: Text('settings.language.title'.tr()),
                subtitle: Text(
                  AwI18n.instance.followsDevice
                      ? 'settings.language.system'.tr()
                      : awLanguageEndonyms[AwI18n
                                .instance
                                .locale
                                .languageCode] ??
                            AwI18n.instance.locale.languageCode,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLanguagePicker(context),
              ),
              // OPH-174 (DESIGN §17): how dates are DISPLAYED. The row and the
              // picker show results, never patterns — nobody should have to
              // read `dd.MM.yyyy` to choose how their app looks.
              ListTile(
                key: const Key('settings-date-format'),
                leading: const Icon(Icons.event_note_outlined),
                title: Text('settings.dateFormat.title'.tr()),
                subtitle: Text(
                  awFormatDateTime(kAwDateFormatSample, format: format),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showDateFormatPicker(context),
              ),
              // OPH-161: where a day-only task lands. One source of truth for
              // quick-add, the FAB prefill and date pickers.
              ListTile(
                key: const Key('settings-default-task-time'),
                leading: const Icon(Icons.schedule_outlined),
                title: Text('settings.defaultTaskTime.title'.tr()),
                subtitle: Text(
                  'settings.defaultTaskTime.sub'.tr(
                    args: {'time': current.format(context)},
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final picked = await awShowTimePicker(
                    context: context,
                    initialTime: current,
                  );
                  if (picked == null) return;
                  final value =
                      '${picked.hour.toString().padLeft(2, '0')}:'
                      '${picked.minute.toString().padLeft(2, '0')}';
                  await ref.read(defaultTaskTimeProvider.notifier).set(value);
                },
              ),
              // Round 19 #4: what the note SOURCE editor paints. A display
              // preference like the two above it — the note itself is
              // unaffected, only how the writing surface looks.
              ListTile(
                key: const Key('settings-note-source-styling'),
                leading: const Icon(Icons.edit_note_outlined),
                title: Text('settings.noteSourceStyling.title'.tr()),
                subtitle: Text(
                  'settings.noteSourceStyling.${ref.watch(noteSourceStylingChoiceProvider).name}'
                      .tr(),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showNoteSourceStylingPicker(context),
              ),
              // OPH-200 (DESIGN §23 Q5): the floating shortcut button is
              // optional, and turning it off does not remove the feature — the
              // Home app bar grows a ⚡ entry instead. A gesture is never the
              // only path.
              SwitchListTile(
                key: const Key('quick-bubble-toggle'),
                secondary: const Icon(kQuickAccessIcon),
                title: Text('settings.quickBubble'.tr()),
                subtitle: Text('settings.quickBubbleSub'.tr()),
                value: ref.watch(quickBubbleEnabledProvider),
                onChanged: (_) =>
                    ref.read(quickBubbleEnabledProvider.notifier).toggle(),
              ),
              // OPH-111: replay the first-run tour on demand. Start it, then
              // pop back to the shell where the overlay lives — from here that
              // means all the way out of settings.
              ListTile(
                key: const Key('replay-tour'),
                leading: const Icon(Icons.help_outline),
                title: Text('settings.appTour'.tr()),
                subtitle: Text('settings.appTourSub'.tr()),
                onTap: () {
                  ref.read(tourControllerProvider.notifier).start();
                  context.go('/home');
                },
              ),
            ],
          ),
        ),
        // OPH-337: only where there is a widget to set (ADR-0010).
        if (widgetsSupportedPlatform) ...[
          const SizedBox(height: AwSpace.x3),
          const _WidgetSettingsCard(),
        ],
      ],
    );
  }
}

/// How the home-screen and lock-screen widgets look (OPH-337).
///
/// A section of Genel rather than an eighth group: §32 S2 fixes the groups,
/// and S5 puts a new setting inside the structure. Both are device-local, like
/// the date format above — a widget belongs to one device's screen.
class _WidgetSettingsCard extends ConsumerWidget {
  const _WidgetSettingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final privacy = ref.watch(widgetPrivateProvider);
    return Card(
      key: const Key('settings-widget'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AwSpace.x4,
              AwSpace.x4,
              AwSpace.x4,
              AwSpace.x1,
            ),
            child: Text(
              'settings.widget.title'.tr(),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          SwitchListTile(
            key: const Key('settings-widget-compact'),
            secondary: const Icon(Icons.density_small_outlined),
            title: Text('settings.widget.compact'.tr()),
            subtitle: Text('settings.widget.compactSub'.tr()),
            value: ref.watch(widgetCompactProvider),
            onChanged: (_) => ref.read(widgetCompactProvider.notifier).toggle(),
          ),
          SwitchListTile(
            key: const Key('settings-widget-private'),
            secondary: const Icon(Icons.visibility_off_outlined),
            title: Text('settings.widget.private'.tr()),
            subtitle: Text('settings.widget.privateSub'.tr()),
            value: privacy.value ?? false,
            // Live only once the stored answer is known: flipping a value
            // nobody has read yet could undo the person's own choice.
            onChanged: privacy.hasValue
                ? (value) => ref.read(widgetPrivateProvider.notifier).set(value)
                : null,
          ),
        ],
      ),
    );
  }
}

/// Bildirimler & Alarmlar: whether this device can ring, and what it did (§32 S2).
class SettingsNotificationsScreen extends ConsumerWidget {
  const SettingsNotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _SettingsPage(
    title: 'settings.group.notifications'.tr(),
    children: [
      Card(
        child: Column(
          children: [
            // Feedback round 6: an honest status row for the product's
            // backbone — can the alarm actually ring on this device? Tapping
            // re-runs the permission flow.
            const _AlarmStatusTile(),
            // OPH-064: lock-screen privacy — generic notification content
            // ("Bir hatırlatıcın var") instead of task titles.
            SwitchListTile(
              key: const Key('notification-privacy'),
              secondary: const Icon(Icons.notifications_outlined),
              title: Text('settings.privateNotifications'.tr()),
              subtitle: Text('settings.privateNotificationsSub'.tr()),
              value: ref.watch(notificationPrivacyProvider),
              onChanged: (_) =>
                  ref.read(notificationPrivacyProvider.notifier).toggle(),
            ),
            // OPH-179 (DESIGN §18 N1): one destination for how insistent
            // alarms are — chain, snooze order, and (from OPH-181) the sounds.
            ListTile(
              key: const Key('settings-reminder-system'),
              leading: const Icon(Icons.notifications_active_outlined),
              title: Text('reminderSettings.title'.tr()),
              subtitle: Text('reminderSettings.sub'.tr()),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/reminders'),
            ),
            // OPH-448 (#48): which of the person's devices ring urgent
            // alarms — a server setting, one switch per device.
            const DevicesSettingsRow(),
            // OPH-176 (DESIGN §11 A6): what this device DID about alarms.
            // Round 9 was argued from memory; it won't be again.
            ListTile(
              key: const Key('settings-alarm-log'),
              leading: const Icon(Icons.history_outlined),
              title: Text('alarmLog.title'.tr()),
              subtitle: Text('alarmLog.sub'.tr()),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/alarm-log'),
            ),
            // EE-271: what OTHER PEOPLE's actions may send — a different
            // thing from what this phone rings for, and kept on its own
            // screen for the router's reason ("turn these off" must not be
            // ambiguous). Linked from here because this page is where
            // somebody looking for notification settings looks first; the
            // guide sent them to a screen with no door. Team-only, by the
            // replica's roster.
            if (!ref.watch(eeTeamAddressRequiredProvider) &&
                (ref.watch(workspaceRosterProvider).value?.isNotEmpty ?? false))
              ListTile(
                key: const Key('settings-team-notification-prefs'),
                leading: const Icon(Icons.forum_outlined),
                title: Text('settings.teamNotificationPrefs'.tr()),
                subtitle: Text('settings.teamNotificationPrefsSub'.tr()),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/settings/team/notifications'),
              ),
          ],
        ),
      ),
    ],
  );
}

/// Entegrasyonlar: the things AllisWell talks to (§32 S2).
class SettingsIntegrationsScreen extends ConsumerWidget {
  const SettingsIntegrationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => _SettingsPage(
    title: 'settings.group.integrations'.tr(),
    children: [
      // A connected calendar is a person's own and mirrors a WORKSPACE: in an
      // organisation's shared workspaces it would carry everyone's tasks out
      // to one person's calendar, and one person's events in to everyone.
      // So it is not offered there, and the screen says why.
      if (ref.watch(inSharedWorkspacesProvider))
        Card(
          key: const Key('calendar-not-in-shared'),
          child: ListTile(
            leading: const Icon(Icons.event_busy_outlined),
            title: Text('calendar.calendar'.tr()),
            subtitle: Text('calendar.notInShared'.tr()),
          ),
        )
      else ...[
        // OPH-080: the only door to the Epic 08 calendar vertical.
        const GoogleCalendarCard(),
        const SizedBox(height: AwSpace.x3),
        // OPH-078: the device-side twin — hides itself off Apple platforms.
        const AppleCalendarCard(),
        // OPH-380: iCloud / any CalDAV server, from the server — hides itself
        // while the server admin has not turned it on (and nothing is
        // connected). Brings its own top gap, so a hidden card leaves none.
        const CaldavCalendarCard(),
      ],
      const SizedBox(height: AwSpace.x3),
      // OPH-220: AI — hides itself when the server has AI disabled.
      const AiSettingsCard(),
      // OPH-364: the MCP connector URL does NOT hide with it — the connector
      // rides its own switch (ADR-0022), and alliswell.space runs with AI off.
      const SizedBox(height: AwSpace.x3),
      const McpConnectorCard(),
      // OPH-292: API access used to sit here. It moved up to its own
      // top-level group — see the Developer row on the root screen.
    ],
  );
}

/// Geliştirici: the surfaces other software is written against (§32 S2,
/// amended by OPH-292).
///
/// Two rows today, and the pairing is the point: the keys are useless
/// without the reference, and the reference is abstract without a key. A
/// person arriving here wants to automate something, and both halves of
/// that are in one place.
class SettingsDeveloperScreen extends StatelessWidget {
  const SettingsDeveloperScreen({super.key});

  @override
  Widget build(BuildContext context) => _SettingsPage(
    title: 'settings.group.developer'.tr(),
    children: [
      Card(
        child: Column(
          children: [
            ListTile(
              key: const Key('settings-api-keys'),
              leading: const Icon(Icons.vpn_key_outlined),
              title: Text('apiKeys.title'.tr()),
              subtitle: Text('apiKeys.sub'.tr()),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/api-keys'),
            ),
            const Divider(indent: AwSpace.x4, endIndent: AwSpace.x4),
            const ApiDocsRow(),
          ],
        ),
      ),
    ],
  );
}

/// Veri: what this device recorded, and the work already done (§32 S2).
class SettingsDataScreen extends StatelessWidget {
  const SettingsDataScreen({super.key});

  @override
  Widget build(BuildContext context) => _SettingsPage(
    title: 'settings.group.data'.tr(),
    children: [
      Card(
        child: Column(
          children: [
            // OPH-371 (DESIGN §37): moving in from Todoist or TickTick — the
            // first row, the place §32 S2 kept for it.
            ListTile(
              key: const Key('settings-import'),
              leading: const Icon(Icons.move_down_outlined),
              title: Text('import.title'.tr()),
              subtitle: Text('import.sub'.tr()),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/import'),
            ),
            ListTile(
              key: const Key('settings-export'),
              leading: const Icon(Icons.folder_zip_outlined),
              title: Text('export.title'.tr()),
              subtitle: Text('export.sub'.tr()),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/export'),
            ),
            // OPH-186 (DESIGN §20 C4): the archive of finished work. Home
            // keeps today's; everything older lives here.
            ListTile(
              key: const Key('settings-completed'),
              leading: const Icon(Icons.check_circle_outline),
              title: Text('completed.title'.tr()),
              subtitle: Text('completed.sub'.tr()),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/completed'),
            ),
            // OPH-242: what actually reached the app when something was shared
            // to it. Round 17 opened with a report nobody could settle; this
            // is the alarm log's twin for that class of question.
            ListTile(
              key: const Key('settings-share-log'),
              leading: const Icon(Icons.ios_share_outlined),
              title: Text('shareLog.title'.tr()),
              subtitle: Text('shareLog.sub'.tr()),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/share-log'),
            ),
          ],
        ),
      ),
    ],
  );
}

/// Account deletion (App Store 5.1.1(v) / Google Play): the request, the
/// countdown while it is still undoable, and the way out of it.
///
/// The server owns the state — after every action the provider is invalidated
/// and the row re-renders from what the server says, never from a local guess
/// about whether the deletion "probably" went through.
class _DeleteAccountCard extends ConsumerWidget {
  const _DeleteAccountCard();

  Future<void> _request(BuildContext context, WidgetRef ref) async {
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      // Round 13 #2: dialogs go to the ROOT navigator for the same
      // reason sheets do (OPH-212) — inside a shell branch the
      // Scaffold's own bar and FAB paint over them.
      useRootNavigator: true,
      builder: (context) => AlertDialog(
        title: Text('settings.deleteAccount.title'.tr()),
        content: Text('settings.deleteAccount.confirmBody'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text('common.cancel'.tr()),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: scheme.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('settings.deleteAccount.confirm'.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(accountDeletionApiProvider).requestDeletion();
      ref.invalidate(accountDeletionProvider);
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text('settings.deleteAccount.failed'.tr())),
      );
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(accountDeletionApiProvider).cancelDeletion();
      ref.invalidate(accountDeletionProvider);
      messenger.showSnackBar(
        SnackBar(content: Text('settings.deleteAccount.cancelled'.tr())),
      );
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text('settings.deleteAccount.failed'.tr())),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final state = ref.watch(accountDeletionProvider);

    // A pending deletion outranks everything: show the deadline and the undo.
    final pending = state.value;
    if (pending != null && pending.isPending) {
      return Card(
        color: scheme.errorContainer,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.timer_outlined,
                color: scheme.onErrorContainer,
              ),
              title: Text(
                'settings.deleteAccount.pendingTitle'.tr(),
                style: TextStyle(
                  color: scheme.onErrorContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                'settings.deleteAccount.pendingBody'.tr(
                  args: {
                    'date': _formatDeadline(
                      pending.scheduledAt!,
                      ref.watch(dateFormatProvider),
                    ),
                  },
                ),
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AwSpace.x3,
                0,
                AwSpace.x3,
                AwSpace.x3,
              ),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () => _cancel(context, ref),
                  child: Text('settings.deleteAccount.keepAccount'.tr()),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      child: ListTile(
        leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
        title: Text(
          'settings.deleteAccount.title'.tr(),
          style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600),
        ),
        subtitle: Text('settings.deleteAccount.sub'.tr()),
        // Never block the action on a failed status read — the point of this
        // row is that it always works.
        onTap: state.isLoading ? null : () => _request(context, ref),
      ),
    );
  }

  static String _formatDeadline(DateTime at, String dateFormat) =>
      awFormatDateTime(at, format: dateFormat);
}

/// Feedback round 6: the alarm-permission status row. It reports what the OS
/// will actually let an urgent alarm do — in plain language, worst problem
/// first — and a tap re-runs the permission flow (Android: deep-links to the
/// "Alarms & reminders" special access when that is the missing piece). A
/// device that was never asked says so neutrally, and the tap asks (OPH-500).
class _AlarmStatusTile extends ConsumerStatefulWidget {
  const _AlarmStatusTile();

  @override
  ConsumerState<_AlarmStatusTile> createState() => _AlarmStatusTileState();
}

class _AlarmStatusTileState extends ConsumerState<_AlarmStatusTile> {
  late Future<AlarmSupport> _support;
  bool _testing = false;

  /// Back from the system Settings app (OPH-428, IOS-01): the switch that
  /// fixes the problem is flipped there and nothing tells the app, so the
  /// row asks again on every return. FutureBuilder keeps the last answer on
  /// screen until the new one lands.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _support = _probe();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        // A block body: an arrow would return the Future to setState (#19).
        if (mounted) {
          setState(() {
            _support = _probe();
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<AlarmSupport> _probe() async {
    final gateway = ref.read(notificationsGatewayProvider);
    try {
      await gateway.initialize();
      return await gateway.alarmSupport();
    } catch (_) {
      // No notification surface here (web) — nothing to warn about.
      return const AlarmSupport(
        notificationsEnabled: true,
        criticalAlertsEnabled: false,
      );
    }
  }

  Future<void> _request() async {
    // Nothing awaited before it: Safari only prompts from inside the tap.
    await ref.read(alarmPermissionPromptsProvider).ask();
    // A block body: `() => _support = _probe()` RETURNS the Future it assigns,
    // and setState refuses a callback that returns one (#19 found it).
    if (mounted) {
      setState(() {
        _support = _probe();
      });
    }
  }

  Future<void> _fix(AlarmProblem problem) async {
    await showAlarmFixSheet(context, ref, problem);
    // This row probes on its own rather than through the provider the sheet
    // invalidates, so without a probe here it kept naming the problem the
    // sheet had just fixed (#19).
    if (mounted) {
      setState(() {
        _support = _probe();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AlarmSupport>(
      future: _support,
      builder: (context, snapshot) {
        final support = snapshot.data;
        // OPH-277: the cascade is `AlarmSupport.worstProblem` now — one ordered
        // list, shared with the Home banner. This row used to carry its own
        // copy of a two-branch `if` and would have needed five more.
        final problem = support?.worstProblem;
        final subtitle = support == null
            ? 'settings.alarms.checking'.tr()
            : problem != null
            ? 'alarm.problem.${problem.name}'.tr()
            // OPH-500: asked at the first alarm; not a problem, so no amber.
            : support.notAskedYet
            ? 'settings.alarms.notAsked'.tr()
            : support.criticalAlertsEnabled
            ? 'settings.alarms.readyCritical'.tr()
            : 'settings.alarms.ready'.tr();
        return Column(
          children: [
            ListTile(
              key: const Key('alarm-status'),
              leading: Icon(
                problem != null
                    ? Icons.alarm_off_outlined
                    : support?.notAskedYet ?? false
                    ? Icons.alarm_outlined
                    : Icons.alarm_on_outlined,
                // OPH-393: a delivery problem is a warning (amber), not an
                // error — red is for overdue and destructive (§3.3).
                color: problem != null ? context.awTokens.warning : null,
              ),
              title: Text('settings.alarms.title'.tr()),
              subtitle: Text(subtitle),
              // A healthy row is not a dead affordance: re-running the request
              // is still how Android grants "Alarms & reminders", and a re-probe
              // is a reasonable thing to want.
              onTap: problem == null ? _request : () => _fix(problem),
            ),
            // OPH-277: the thing a report about a silent alarm never had — a way
            // to make it happen on purpose, right now, with the log watching.
            ListTile(
              key: const Key('alarm-test'),
              leading: const Icon(Icons.play_circle_outline),
              title: Text('settings.alarms.test'.tr()),
              subtitle: Text(
                'settings.alarms.testSub'.tr(
                  args: {'seconds': '${kAlarmTestDelay.inSeconds}'},
                ),
              ),
              onTap: _testing ? null : _runTest,
            ),
          ],
        );
      },
    );
  }

  Future<void> _runTest() async {
    setState(() => _testing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      // The rehearsal may be the first alarm this device ever sets (OPH-500).
      await ref.read(alarmPermissionPromptsProvider).once();
      if (!mounted) return;
      final delivery = await ref
          .read(notificationsGatewayProvider)
          .scheduleTestAlarm(
            title: 'settings.alarms.testTitle'.tr(),
            body: 'settings.alarms.testBody'.tr(),
            after: kAlarmTestDelay,
            soundName:
                (await ref
                        .read(alarmSoundResolverProvider)
                        .resolve(ref.read(alarmSoundChoiceProvider)))
                    .name,
          );
      await ref
          .read(alarmLogProvider)
          .record(
            event: AlarmLogEvent.test,
            lane: AlarmLogLane.notification,
            urgent: true,
            sound: delivery.sound,
            level: delivery.level,
            fireAt: DateTime.now().toUtc().add(kAlarmTestDelay),
            detail: 'user-requested rehearsal',
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'settings.alarms.testArmed'.tr(
              args: {'seconds': '${kAlarmTestDelay.inSeconds}'},
            ),
          ),
        ),
      );
    } on Object catch (error) {
      // The failure IS the diagnosis — saying "armed" here would be the lie
      // this whole round is about.
      await ref
          .read(alarmLogProvider)
          .record(
            event: AlarmLogEvent.degraded,
            lane: AlarmLogLane.notification,
            detail: 'test alarm failed: $error',
          );
      messenger.showSnackBar(
        SnackBar(content: Text('settings.alarms.testFailed'.tr())),
      );
    } finally {
      if (mounted) {
        setState(() {
          _testing = false;
          _support = _probe();
        });
      }
    }
  }
}

/// OPH-174 (DESIGN §17 D2): the date-format picker. Every row is the SAME sample
/// instant rendered in that option, because a result is what the user is
/// choosing — a pattern like `dd.MM.yyyy` is a technical concept and those never
/// reach end-user UI (round 1's rule, the same one that banned hex codes).
Future<void> showDateFormatPicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    // OPH-212: the ROOT navigator. Pushed into a shell branch, a sheet
    // renders UNDER the shell's own glass bar and FAB — they are painted by
    // the Scaffold that owns the branch, above its body.
    useRootNavigator: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => const _DateFormatPickerSheet(),
  );
}

class _DateFormatPickerSheet extends ConsumerWidget {
  const _DateFormatPickerSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(dateFormatProvider);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AwSpace.x4,
              AwSpace.x1,
              AwSpace.x4,
              AwSpace.x2,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'settings.dateFormat.title'.tr(),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          for (final spec in kAwDateFormats)
            ListTile(
              key: Key('date-format-${spec.id}'),
              // The result IS the label; the system option says what it follows
              // (otherwise, in Turkish, it would look like a duplicate row).
              title: Text(
                awFormatDateTime(kAwDateFormatSample, format: spec.id),
              ),
              subtitle: spec.id == kAwSystemDateFormat
                  ? Text('settings.dateFormat.system'.tr())
                  : null,
              trailing: spec.id == current ? const Icon(Icons.check) : null,
              onTap: () async {
                await ref.read(dateFormatProvider.notifier).set(spec.id);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
    );
  }
}

/// Round 19 #4: the source-editor styling picker.
///
/// Every row renders the SAME markdown line in the style it names, for the
/// reason the date-format picker shows dates rather than patterns: a person is
/// choosing a result, and "markersOnly" is a technical concept that must never
/// reach the end user by itself.
Future<void> showNoteSourceStylingPicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) => const _NoteSourceStylingSheet(),
  );
}

/// One line with a bit of everything the report was about: a heading marker,
/// a bold run and a highlight. Not localized — it is markdown SOURCE, and the
/// point is to see the `#`/`**`/`==` characters themselves.
const String _kSourceStylingSample = '# Başlık **kalın** ==vurgu==';

class _NoteSourceStylingSheet extends ConsumerWidget {
  const _NoteSourceStylingSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(noteSourceStylingChoiceProvider);
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AwSpace.x4,
              AwSpace.x1,
              AwSpace.x4,
              AwSpace.x2,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'settings.noteSourceStyling.title'.tr(),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          for (final styling in MdSyntaxStyling.values)
            ListTile(
              key: Key('note-source-styling-${styling.name}'),
              title: _SourceStylingSample(styling: styling),
              subtitle: Text('settings.noteSourceStyling.${styling.name}'.tr()),
              trailing: styling == current ? const Icon(Icons.check) : null,
              onTap: () async {
                await ref
                    .read(noteSourceStylingProvider.notifier)
                    .set(styling.name);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
        ],
      ),
    );
  }
}

/// The sample, painted by the REAL controller rather than a hand-made
/// imitation — a preview that can disagree with the editor is worse than none.
class _SourceStylingSample extends StatefulWidget {
  const _SourceStylingSample({required this.styling});

  final MdSyntaxStyling styling;

  @override
  State<_SourceStylingSample> createState() => _SourceStylingSampleState();
}

class _SourceStylingSampleState extends State<_SourceStylingSample> {
  late final MdSourceController _controller =
      MdSourceController(text: _kSourceStylingSample)
        ..styling = widget.styling
        ..selection = const TextSelection.collapsed(offset: -1);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyLarge!;
    return Text.rich(
      _controller.buildTextSpan(
        context: context,
        style: base,
        withComposing: false,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// OPH-121: the language override picker — "System default" (follow the device)
/// plus every shipped locale by its own name (endonym). The current choice
/// carries a check. Picking one persists it and rebuilds the app (AwI18n).
Future<void> showLanguagePicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    // OPH-212: the ROOT navigator. Pushed into a shell branch, a sheet
    // renders UNDER the shell's own glass bar and FAB — they are painted by
    // the Scaffold that owns the branch, above its body.
    useRootNavigator: true,
    showDragHandle: true,
    builder: (context) => const _LanguagePickerSheet(),
  );
}

class _LanguagePickerSheet extends ConsumerWidget {
  const _LanguagePickerSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = AwI18n.instance;
    // OPH-126: also push the choice to the account (best-effort) so it can
    // follow the user to another device.
    final syncToAccount = ref.read(accountLocaleSyncProvider);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AwSpace.x4,
              AwSpace.x1,
              AwSpace.x4,
              AwSpace.x2,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'settings.language.title'.tr(),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          _LanguageOption(
            key: const Key('language-system'),
            label: 'settings.language.system'.tr(),
            selected: i18n.followsDevice,
            onTap: () async {
              await i18n.useSystemLocale();
              unawaited(syncToAccount(i18n.locale.languageCode));
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
          for (final locale in awSupportedLocales)
            _LanguageOption(
              key: Key('language-${locale.languageCode}'),
              label:
                  awLanguageEndonyms[locale.languageCode] ??
                  locale.languageCode,
              selected:
                  !i18n.followsDevice &&
                  i18n.locale.languageCode == locale.languageCode,
              onTap: () async {
                await i18n.setLocale(locale);
                unawaited(syncToAccount(locale.languageCode));
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          const SizedBox(height: AwSpace.x2),
        ],
      ),
    );
  }
}

class _LanguageOption extends StatelessWidget {
  const _LanguageOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      title: Text(label),
      trailing: selected ? Icon(Icons.check, color: scheme.primary) : null,
      onTap: onTap,
    );
  }
}
