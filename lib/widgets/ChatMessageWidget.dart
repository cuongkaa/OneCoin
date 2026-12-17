import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../utils/ai_persona_provider.dart';
import '../utils/theme_provider.dart';
import 'AiMascotWidget.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final bool isTyping;

  ChatMessage({
    required this.text,
    required this.isUser,
    this.isTyping = false,
  });
}

class ChatMessageWidget extends StatelessWidget {
  final ChatMessage message;

  const ChatMessageWidget({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final persona = context.watch<AiPersonaProvider>().persona;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 7.0, horizontal: 16.0),
      child: Row(
        mainAxisAlignment:
            message.isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!message.isUser)
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: AiMascotWidget(
                persona: persona,
                size: 38,
                animate: false,
              ),
            ),
          Flexible(
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 15.0, vertical: 11.5),
              decoration: BoxDecoration(
                color: message.isUser
                    ? AppPalette.primary
                    : (isDark ? AppPalette.darkCard : Colors.white),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: message.isUser
                      ? const Radius.circular(20)
                      : const Radius.circular(5),
                  bottomRight: message.isUser
                      ? const Radius.circular(5)
                      : const Radius.circular(20),
                ),
                border: message.isUser
                    ? null
                    : Border.all(
                        color: isDark
                            ? AppPalette.darkBorder
                            : AppPalette.mintBorder,
                      ),
                boxShadow: message.isUser || isDark
                    ? null
                    : [
                        BoxShadow(
                          color: AppPalette.primary.withValues(alpha: 0.06),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
              ),
              child: message.isTyping
                  ? const SizedBox(
                      width: 44,
                      height: 20,
                      child: Center(
                        child: Text(
                          '• • •',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppPalette.primary,
                          ),
                        ),
                      ),
                    )
                  : Text(
                      message.text,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.4,
                        fontWeight:
                            message.isUser ? FontWeight.w600 : FontWeight.w500,
                        color: message.isUser
                            ? Colors.white
                            : (isDark
                                ? AppPalette.textPrimaryDark
                                : AppPalette.textPrimaryLight),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
