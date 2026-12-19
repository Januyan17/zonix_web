import 'package:flutter/material.dart';

import 'package:zonixweb/core/theme/app_dimens.dart';
import 'package:zonixweb/core/widgets/zonix_chrome.dart';
import 'package:zonixweb/features/shops/services/shop_service.dart';
import 'package:zonixweb/features/support/models/support_conversation.dart';
import 'package:zonixweb/features/support/widgets/support_conversation_view.dart';

class SupportConversationScreen extends StatelessWidget {
  const SupportConversationScreen({
    super.key,
    required this.conversation,
    required this.shopService,
  });

  final SupportConversation conversation;
  final ShopService shopService;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: Colors.white,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        flexibleSpace: const ZonixHeaderBackground(),
        title: Text(
          conversation.displayShopName,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: ZonixBackdrop(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppDimens.spacing12),
            child: SupportConversationView(
              ownerUid: conversation.ownerUid,
              conversation: conversation,
              shopService: shopService,
              onDeleted: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
      ),
    );
  }
}
