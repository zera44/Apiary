import 'package:flutter/material.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../data/sharing.dart';
import '../l10n/l10n.dart';
import '../services/sharing.dart';
import '../ui/common.dart';
import '../ui/pick_sheet.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';

/// «Мої пасіки» → «Додати помічника»: форма запрошення (логін - пошта
/// Google; доступ до всіх пасік чи до однієї; склад і фінанси), мої
/// помічники («Забрати доступ») і запрошення, що ще чекають відповіді.
class HelpersScreen extends StatefulWidget {
  final Repository repo;

  /// Відкрили з певної пасіки - її й запропонувати для «Лише до цієї пасіки».
  final String? apiaryId;
  const HelpersScreen({super.key, required this.repo, this.apiaryId});

  static Future<void> open(BuildContext context, Repository repo, {String? apiaryId}) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => HelpersScreen(repo: repo, apiaryId: apiaryId),
        ),
      );

  @override
  State<HelpersScreen> createState() => _HelpersScreenState();
}

class _HelpersScreenState extends State<HelpersScreen> {
  SharingService get _sharing => SharingService.current;
  final _email = TextEditingController();
  bool _all = true;
  HelperRights _rights = const HelperRights(stock: true);
  String? _apiary;
  List<Apiary> _apiaries = const [];
  List<Member> _members = const [];
  List<Invitation> _sent = const [];
  String? _result;
  bool _resultOk = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _apiary = widget.apiaryId;
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final mine = [
      for (final a in await widget.repo.listApiaries())
        if (a.isMine) a,
    ];
    final members = await _sharing.helpers();
    final sent = await _sharing.sent();
    if (!mounted) return;
    setState(() {
      _apiaries = mine;
      if (_apiary == null || !mine.any((a) => a.id == _apiary)) {
        _apiary = mine.isEmpty ? null : mine.first.id;
      }
      _members = members;
      _sent = sent;
    });
  }

  String _apiaryName(String? id) =>
      _apiaries.where((a) => a.id == id).map((a) => a.name).firstOrNull ?? '';

  Future<void> _invite() async {
    if (_busy) return;
    final email = _email.text;
    setState(() {
      _busy = true;
      _result = null;
    });
    final one = !_all && _apiary != null;
    final (outcome, details) = await _sharing.invite(
      email,
      apiaryIds: one ? [_apiary!] : null,
      apiaryNames: one ? [_apiaryName(_apiary)] : const [],
      rights: _rights,
    );
    final e = normalizeEmail(email);
    final text = switch (outcome) {
      InviteOutcome.sent => tr.inviteSent(e),
      InviteOutcome.noSuchUser => tr.inviteNoSuchUser(e),
      InviteOutcome.alreadyHasAccess => tr.inviteAlready(e),
      InviteOutcome.needsRights => tr.inviteNeedsRights(e),
      InviteOutcome.alreadyInvited => tr.inviteAlreadyPending(e),
      InviteOutcome.self => tr.inviteSelf,
      InviteOutcome.invalidEmail => tr.inviteInvalidEmail,
      InviteOutcome.unavailable => tr.sharingUnavailable,
      InviteOutcome.failed => tr.inviteFailed(details ?? ''),
    };
    if (outcome == InviteOutcome.sent) _email.clear();
    await _load();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = text;
      _resultOk = outcome == InviteOutcome.sent;
    });
  }

  /// Посилання-запрошення (замість пошти): ті самі пасіки й склад, що вибрано
  /// у формі; надсилається будь-яким месенджером.
  Future<void> _link() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    final one = !_all && _apiary != null;
    final (outcome, url, details) =
        await _sharing.createLink(apiaryIds: one ? [_apiary!] : null, rights: _rights);
    if (!mounted) return;
    if (outcome != LinkOutcome.created || url == null) {
      setState(() {
        _busy = false;
        _resultOk = false;
        _result = switch (outcome) {
          LinkOutcome.unavailable => tr.sharingUnavailable,
          LinkOutcome.tooMany => tr.inviteLinkTooMany,
          _ => tr.inviteLinkFailed(details ?? ''),
        };
      });
      return;
    }
    final text = tr.inviteLinkShare('$url');
    var shared = false;
    try {
      final r = await SharePlus.instance.share(ShareParams(text: text));
      shared = r.status != ShareResultStatus.unavailable;
    } catch (_) {}
    if (!shared) await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _resultOk = true;
      _result = shared ? null : tr.inviteLinkCopied;
    });
  }

  Future<void> _revoke(Member m) async {
    final ok = await showConfirm(
      context,
      title: tr.revokeTitle,
      text: tr.revokeText(m.email),
      confirmText: tr.revokeAccess,
      cancelText: tr.cancel,
    );
    if (!ok) return;
    await _guarded(() => _sharing.revoke(m));
  }

  Future<void> _guarded(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: SnackText(tr.inviteFailed('$e'), kind: SnackKind.error)));
      }
    }
    await _load();
  }

  String _scope(String? apiaryId, List<String> names) {
    if (apiaryId == null && names.isEmpty) return tr.helperAllApiaries;
    return apiaryId != null ? _apiaryName(apiaryId) : names.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final on = _sharing.available;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            TopBar(title: tr.helpersTitle, onBack: () => Navigator.maybePop(context)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (!on) ...[
                    Text(
                      tr.sharingUnavailable,
                      style: TextStyle(color: AppColors.danger, fontSize: 13.5),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _section(tr.addHelper, [
                    LabeledField(
                      label: tr.helperLogin,
                      above: true,
                      field: (_) => TextField(
                        controller: _email,
                        enabled: on,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        style: TextStyle(color: AppColors.text),
                        decoration: InputDecoration(hintText: tr.helperLoginHint, hintMaxLines: 1),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // не вміщуються поруч (великий шрифт) - одна під одною
                    ButtonRow(gap: 8, buttons: [
                      _choice(tr.accessAll, _all, on ? () => setState(() => _all = true) : null),
                      _choice(tr.accessOne, !_all, on && _apiaries.isNotEmpty ? () => setState(() => _all = false) : null),
                    ]),
                    if (!_all && _apiaries.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      PickField<String>(
                        title: tr.chooseApiary,
                        value: _apiary,
                        hint: tr.chooseApiary,
                        options: [for (final a in _apiaries) (value: a.id, label: a.name)],
                        onChanged: on ? (v) => setState(() => _apiary = v) : null,
                      ),
                    ],
                    const SizedBox(height: 14),
                    _rightsBox('new', _rights, on ? (r) => setState(() => _rights = r) : null),
                    const SizedBox(height: 10),
                    PillButton(
                      text: tr.sendInvite,
                      bg: AppColors.accent,
                      height: 44,
                      width: double.infinity,
                      onPressed: on && !_busy ? _invite : null,
                    ),
                    const SizedBox(height: 8),
                    PillButton(
                      key: const ValueKey('invite-link'),
                      text: tr.inviteLinkButton,
                      bg: AppColors.neutralBtn,
                      fg: AppColors.text,
                      height: 44,
                      width: double.infinity,
                      onPressed: on && !_busy ? _link : null,
                    ),
                    const SizedBox(height: 6),
                    Text(tr.inviteLinkHint, style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
                    if (_result != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _result!,
                        style: TextStyle(
                          color: _resultOk ? AppColors.grass : AppColors.danger,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ]),
                  _section(tr.helpersTitle, [
                    if (_members.isEmpty)
                      Text(tr.helpersNone, style: TextStyle(color: AppColors.textMuted)),
                    for (final m in _members) _memberTile(m),
                  ]),
                  if (_sent.isNotEmpty)
                    _section(tr.invitesSentTitle, [
                      for (final i in _sent)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(i.toEmail, style: TextStyle(color: AppColors.text)),
                          subtitle: Text(
                            _scope(null, i.apiaryNames),
                            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                          ),
                          trailing: IconButton(
                            tooltip: tr.inviteCancel,
                            icon: Icon(TablerIcons.x, color: AppColors.textMuted),
                            onPressed: () => _guarded(() => _sharing.cancel(i)),
                          ),
                        ),
                    ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _saving = false;

  /// Перемикач рухається одразу; сервер не прийняв - [_load] поверне, як було.
  Future<void> _setRights(Member m, HelperRights r) async {
    setState(() {
      _saving = true;
      _members = [for (final x in _members) x.id == m.id ? x.withRights(r) : x];
    });
    await _guarded(() => _sharing.setRights(m, r));
    if (mounted) setState(() => _saving = false);
  }

  /// «Що йому можна»: чотири перемикачі. Видаляти вулики можна лише тому, хто змінює карту.
  Widget _rightsBox(String id, HelperRights r, ValueChanged<HelperRights>? onChanged) {
    Widget row(String key, String title, bool value, HelperRights Function(bool) next, {String? hint, bool can = true}) =>
        SwitchListTile(
          key: ValueKey('right-$key-$id'),
          contentPadding: EdgeInsets.zero,
          title: Text(title, style: TextStyle(color: can ? AppColors.text : AppColors.textMuted, fontSize: 15)),
          subtitle: hint == null ? null : Text(hint, style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
          value: value,
          onChanged: onChanged == null || !can ? null : (v) => onChanged(next(v)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr.helperRights, style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700)),
      const SizedBox(height: 2),
      Text(tr.helperRightAlways, style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
      row('stock', tr.helperRightStock, r.stock, (v) => r.copyWith(stock: v)),
      row('fin', tr.helperRightFin, r.fin, (v) => r.copyWith(fin: v)),
      row('map', tr.helperRightMap, r.map, (v) => r.copyWith(map: v), hint: tr.helperRightMapHint),
      row('delete', tr.helperRightDelete, r.delete, (v) => r.copyWith(delete: v), can: r.map),
    ]);
  }

  Widget _memberTile(Member m) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
    decoration: BoxDecoration(color: AppColors.bgLight, borderRadius: BorderRadius.circular(12)),
    // свій шар Material: перемикач і кнопки малюють відгук на дотик поверх тла
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            m.email,
            style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          Text(
            _scope(m.apiaryId, const []),
            style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 10),
          _rightsBox(m.id, m.rights, _saving ? null : (r) => _setRights(m, r)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => _revoke(m),
              child: Text(tr.revokeAccess, style: TextStyle(color: AppColors.danger)),
            ),
          ),
        ],
      ),
    ),
  );

  PillButton _choice(String text, bool selected, VoidCallback? onTap) => PillButton(
    text: text,
    bg: selected ? AppColors.accent : AppColors.darkBtn,
    fg: selected ? Colors.white : AppColors.text,
    height: 48,
    fontSize: 13,
    onPressed: onTap,
  );

  Widget _section(String title, List<Widget> children) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: AppColors.panel,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.hive.withValues(alpha: 0.35)),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}
