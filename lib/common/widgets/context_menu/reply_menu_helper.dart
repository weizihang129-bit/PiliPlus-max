part of 'package:PiliPlus/pages/video/reply/widgets/reply_item_grpc.dart';

void showReplyCopyDialog(
  BuildContext context,
  String message,
  Map<String, Emote> emotes,
) {
  bool showEmote = false;
  showDialog(
    context: context,
    builder: (context) => Dialog(
      constraints: const BoxConstraints.tightFor(width: 380),
      child: Padding(
        padding: const .symmetric(horizontal: 20, vertical: 16),
        child: SelectionArea(
          contextMenuBuilder: (_, state) {
            final buttonItems = state.contextMenuButtonItems;
            if (emotes.isNotEmpty) {
              buttonItems.insertOrAdd(
                3,
                ContextMenuButtonItem(
                  label: showEmote ? '文本' : '表情',
                  onPressed: () {
                    state.hideAndClear();
                    showEmote = !showEmote;
                    (context as Element).markNeedsBuild();
                  },
                ),
              );
            }
            state.addLaunchMenuIfNeeded(buttonItems, index: 4);
            if (state.isUncollapsed) {
              buttonItems.add(
                ContextMenuButtonItem(
                  onPressed: () {
                    final selected = state.selectedText ?? '';
                    if (selected.isEmpty) return;
                    String text = RegExp.escape(selected);
                    if (ReplyGrpc.enableFilter) text = '|$text';

                    showConfirmDialog(
                      context: context,
                      title: const Text('是否确认评论过滤的变更：'),
                      content: Text.rich(
                        TextSpan(
                          text: ReplyGrpc.replyRegExp.pattern,
                          children: [
                            TextSpan(
                              text: text,
                              style: const TextStyle(
                                color: Colors.green,
                                fontWeight: .bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      onConfirm: () {
                        // 2.2.1.57：词库已改为 <key>V2 JSON，旧单串 key 不再被读取；
                        // 按普通词（字面量匹配）追加进词库并立即刷新运行时正则
                        final store = BanWordStore.load(
                          SettingBoxKey.banWordForReply,
                        );
                        final next = store.plain.contains(selected)
                            ? store
                            : BanWordSet(
                                plain: <String>[...store.plain, selected],
                                regex: store.regex,
                                globalPlain: store.globalPlain,
                                globalRegex: store.globalRegex,
                              );
                        if (!identical(next, store)) {
                          BanWordStore.save(
                            SettingBoxKey.banWordForReply,
                            next,
                          );
                        }
                        final regExp = next.buildRegExp();
                        ReplyGrpc.replyRegExp = regExp;
                        ReplyGrpc.enableFilter = regExp.pattern.isNotEmpty;
                        GlobalBanFilter.reload();
                        SmartDialog.showToast('已保存');
                      },
                    );
                  },
                  label: '加入过滤',
                ),
              );
            }
            return AdaptiveTextSelectionToolbar.buttonItems(
              buttonItems: buttonItems,
              anchors: state.contextMenuAnchors,
            );
          },
          child: SingleChildScrollView(
            child: Text.rich(
              showEmote
                  ? TextSpan(
                      children: emotes.entries.mapIndexed(
                        (i, e) {
                          final emote = e.value;
                          final size = emote.size.toInt() * 25.0;
                          return TextSpan(
                            children: [
                              if (i != 0) const TextSpan(text: '\n\n'),
                              WidgetSpan(
                                child: NetworkImgLayer(
                                  src: emote.url,
                                  type: .emote,
                                  width: size,
                                  height: size,
                                ),
                              ),
                              TextSpan(text: '\n${e.key}\n${emote.url}'),
                            ],
                          );
                        },
                      ).toList(),
                    )
                  : TextSpan(text: message),
              style: const TextStyle(fontSize: 15, height: 1.7),
            ),
          ),
        ),
      ),
    ),
  );
}
