import 'package:flutter/material.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/widgets/empty_state.dart';
import 'package:zonixweb/core/widgets/zonix_chrome.dart';
import 'package:zonixweb/features/auth/services/auth_service.dart';
import 'package:zonixweb/features/contact_zonix/services/supabase_admin_check.dart';
import 'package:zonixweb/features/contact_zonix/widgets/supabase_setup_banner.dart';
import 'package:zonixweb/features/shell/widgets/admin_shell.dart';
import 'package:zonixweb/features/shops/services/shop_service.dart';
import 'package:zonixweb/features/support/models/support_conversation.dart';
import 'package:zonixweb/features/support/screens/support_conversation_screen.dart';
import 'package:zonixweb/features/support/services/support_service.dart';
import 'package:zonixweb/features/support/widgets/support_bits.dart';
import 'package:zonixweb/features/support/widgets/support_conversation_view.dart';
import 'package:zonixweb/features/support/widgets/support_inbox_panel.dart';
import 'package:zonixweb/features/support/widgets/support_settings_tab.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({
    super.key,
    required this.authService,
    required this.shopService,
  });

  final AuthService authService;
  final ShopService shopService;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  static const _splitBreakpoint = 980.0;

  bool? _adminRecognised;
  SupportConversation? _selected;

  @override
  void initState() {
    super.initState();
    _checkAdmin();
  }

  Future<void> _checkAdmin() async {
    if (_adminRecognised != null) setState(() => _adminRecognised = null);
    final ok = await supabaseRecognisesAdmin();
    if (mounted) setState(() => _adminRecognised = ok);
  }

  void _open(SupportConversation conversation, bool split) {
    if (split) {
      setState(() => _selected = conversation);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SupportConversationScreen(
          conversation: conversation,
          shopService: widget.shopService,
        ),
      ),
    );
  }

  Widget _inboxTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final split = constraints.maxWidth >= _splitBreakpoint;
        final narrow = constraints.maxWidth < 600;
        final selected = _selected;

        final inbox = SupportInboxPanel(
          selectedOwnerUid: split ? selected?.ownerUid : null,
          onSelect: (c) => _open(c, split),
        );

        final Widget content;
        if (split) {
          content = Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 380, child: inbox),
              const SizedBox(width: AppDimens.spacing16),
              Expanded(
                child: selected == null
                    ? Container(
                        decoration: supportPanelDecoration(),
                        child: const SingleChildScrollView(
                          child: EmptyState(
                            icon: Icons.forum_outlined,
                            title: 'Pick a conversation',
                            message:
                                'Choose a shop from the inbox to read and '
                                'reply to its messages.',
                          ),
                        ),
                      )
                    : SupportConversationView(
                        key: ValueKey(selected.ownerUid),
                        ownerUid: selected.ownerUid,
                        conversation: selected,
                        shopService: widget.shopService,
                        onClose: () => setState(() => _selected = null),
                        onDeleted: () => setState(() => _selected = null),
                      ),
              ),
            ],
          );
        } else {
          content = inbox;
        }

        return Padding(
          padding: EdgeInsets.all(narrow ? AppDimens.spacing12 : 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppDimens.pageMaxWidthWide,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_adminRecognised == false) ...[
                    SupabaseSetupBanner(onRetry: _checkAdmin),
                    const SizedBox(height: AppDimens.spacing12),
                  ],
                  Expanded(child: content),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AdminShell(
      authService: widget.authService,
      shopService: widget.shopService,
      current: AdminPage.support,
      body: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            Stack(
              children: [
                const Positioned.fill(child: ZonixHeaderBackground()),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 22, 20, 10),
                      child: _Heading(),
                    ),
                    ZonixPillTabBar(
                      maxWidth: 420,
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                      tabs: [
                        ListenableBuilder(
                          listenable: supportInboxFeed,
                          builder: (context, _) {
                            final count = supportUnreadTotal();
                            return ZonixTabLabel(
                              icon: Badge(
                                isLabelVisible: count > 0,
                                label: Text('$count'),
                                child: const Icon(Icons.forum_outlined),
                              ),
                              label: 'Inbox',
                            );
                          },
                        ),
                        const ZonixTabLabel(
                          icon: Icon(Icons.tune_rounded),
                          label: 'Settings',
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _inboxTab(),
                  SupportSettingsTab(
                    adminRecognised: _adminRecognised,
                    onRecheckAdmin: _checkAdmin,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const GlowIconTile(icon: Icons.forum_rounded),
        const SizedBox(width: AppDimens.spacing14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'HELP DESK',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  color: Color(0xF238BDF6),
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Support',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Messages and photos shop owners send from the Zonix app, and '
                'how many they can send',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppDimens.fontLabel,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
