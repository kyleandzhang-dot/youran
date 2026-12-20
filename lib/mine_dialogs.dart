import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'dream_theme.dart';
import 'features/novel/behavior_model_picker.dart';
import 'features/novel/novel_settings_service.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'api/api_client.dart';
import 'api/mine_api.dart';
import 'api/model_config_api.dart';

class MineDialogs {
  MineDialogs._();

  static Future<String?> editName(
    BuildContext context, {
    required String currentName,
  }) async {
    final controller = TextEditingController(text: currentName);
    var saving = false;
    String? error;

    final result = await _showForm<String>(
      context,
      title: '修改昵称',
      builder: (dialogContext, setState) {
        Future<void> submit() async {
          final name = controller.text.trim();
          if (name.isEmpty || saving || name == currentName) return;
          setState(() {
            saving = true;
            error = null;
          });
          try {
            await MineApi.updateUserName(name);
            if (dialogContext.mounted) {
              Navigator.of(dialogContext).pop(name);
            }
          } on ApiException catch (e) {
            if (!dialogContext.mounted) return;
            setState(() {
              saving = false;
              error = e.message;
            });
          } catch (_) {
            if (!dialogContext.mounted) return;
            setState(() {
              saving = false;
              error = '修改失败，请稍后重试';
            });
          }
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _formInput(
              controller: controller,
              hint: '输入新的昵称',
              autofocus: true,
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              _formError(error!),
            ],
            const SizedBox(height: 20),
            _formButton(
              label: saving ? '保存中...' : '保存',
              enabled: !saving,
              onTap: submit,
            ),
          ],
        );
      },
    );

    controller.dispose();
    return result;
  }

  /// 手机端头像编辑：使用统一的浅色主题弹窗。
  static Future<String?> editAvatar(BuildContext context) async {
    Uint8List? selectedBytes;
    String selectedFilename = 'avatar.webp';
    bool uploading = false;
    String? error;

    return _showForm<String>(
      context,
      title: '更换头像',
      builder: (dialogContext, setState) {
        Future<void> pickImage() async {
          if (uploading) return;
          setState(() => error = null);

          FilePickerResult? picked;
          try {
            picked = await FilePicker.pickFiles(
              type: FileType.image,
              allowMultiple: false,
              withData: true,
            );
          } catch (_) {
            return;
          }

          if (picked == null || picked.files.isEmpty) return;
          final file = picked.files.first;
          final bytes = file.bytes;

          if (bytes == null || bytes.isEmpty) {
            if (!dialogContext.mounted) return;
            setState(() {
              error = '无法读取所选图片，请重新选择';
            });
            return;
          }

          if (!dialogContext.mounted) return;
          setState(() {
            selectedBytes = Uint8List.fromList(bytes);
            selectedFilename = file.name.trim().isEmpty
                ? 'avatar.webp'
                : file.name.trim();
            error = null;
          });
        }

        Future<void> submit() async {
          final bytes = selectedBytes;
          if (uploading || bytes == null || bytes.isEmpty) return;

          setState(() {
            uploading = true;
            error = null;
          });

          try {
            final uploadBytes = selectedFilename.toLowerCase().endsWith('.webp')
                ? bytes
                : await _convertImageToWebp(bytes);
            final uploadFilename = _webpFileName(selectedFilename);

            final url = await MineApi.uploadAndUpdateAvatar(
              bytes: uploadBytes,
              filename: uploadFilename,
            );
            if (!dialogContext.mounted) return;
            Navigator.of(dialogContext).pop(url);
          } on ApiException catch (e) {
            if (!dialogContext.mounted) return;
            setState(() {
              uploading = false;
              error = e.message;
            });
          } catch (e) {
            if (!dialogContext.mounted) return;
            final message = e
                .toString()
                .replaceFirst('Exception: ', '')
                .replaceFirst('ApiException: ', '')
                .trim();
            setState(() {
              uploading = false;
              error = message.isEmpty ? '头像上传失败，请稍后重试' : message;
            });
          }
        }

        final hasImage = selectedBytes != null;
        final textMuted = DreamTheme.muted;

        return PopScope(
          canPop: !uploading,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: GestureDetector(
                  onTap: uploading ? null : pickImage,
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: DreamTheme.field,
                      border: Border.all(
                        color: hasImage
                            ? const Color(0xFF9BD991)
                            : DreamTheme.line,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: hasImage
                        ? Image.memory(
                            selectedBytes!,
                            width: 112,
                            height: 112,
                            fit: BoxFit.cover,
                          )
                        : Icon(
                            LucideIcons.imagePlus,
                            size: 30,
                            color: DreamTheme.muted,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                hasImage ? '点击头像可以重新选择图片' : '选择一张图片作为新的头像',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: textMuted,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 18),
              if (error != null) ...[
                const SizedBox(height: 10),
                _formError(error!),
              ],
              const SizedBox(height: 14),
              _formButton(
                label: uploading
                    ? '正在保存...'
                    : hasImage
                        ? '确认保存'
                        : '请先选择图片',
                enabled: hasImage && !uploading,
                onTap: submit,
              ),
            ],
          ),
        );
      },
    );
  }

  static Future<Uint8List> _convertImageToWebp(Uint8List bytes) async {
    final converted = await FlutterImageCompress.compressWithList(
      bytes,
      minWidth: 256,
      minHeight: 256,
      quality: 70,
      format: CompressFormat.webp,
      keepExif: false,
    );
    if (converted.isEmpty) {
      throw Exception('图片转换 WebP 失败');
    }
    return converted;
  }

  static String _webpFileName(String originalName) {
    final trimmed = originalName.trim();
    final dot = trimmed.lastIndexOf('.');
    final base = dot > 0 ? trimmed.substring(0, dot) : trimmed;
    final safeBase = base.isEmpty ? 'avatar' : base;
    return '$safeBase.webp';
  }

  static Future<MineCheckinResult?> checkin(BuildContext context) async {
    MineCheckinStatus? status;
    MineCheckinResult? successResult;
    bool loading = true;
    bool submitting = false;
    bool loadStarted = false;
    String? error;

    final background = DreamTheme.panel;
    final fieldBackground = DreamTheme.field;
    final border = DreamTheme.line;
    final textPrimary = DreamTheme.ink;
    final textSecondary = DreamTheme.muted;
    final textMuted = DreamTheme.muted;
    const themeGreen = DreamTheme.green;

    return showGeneralDialog<MineCheckinResult>(
      context: context,
      barrierDismissible: !submitting,
      barrierLabel: '关闭签到',
      barrierColor: DreamTheme.scrim,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.transparent,
          child: SafeArea(
            child: StatefulBuilder(
              builder: (context, setState) {
                if (!loadStarted) {
                  loadStarted = true;
                  Future<void>(() async {
                    try {
                      final next = await MineApi.getCheckinStatus();
                      if (!dialogContext.mounted) return;
                      setState(() {
                        status = next;
                        loading = false;
                        error = null;
                      });
                    } on ApiException catch (e) {
                      if (!dialogContext.mounted) return;
                      setState(() {
                        loading = false;
                        error = e.message;
                      });
                    } catch (_) {
                      if (!dialogContext.mounted) return;
                      setState(() {
                        loading = false;
                        error = '签到状态获取失败，请稍后重试';
                      });
                    }
                  });
                }

                Future<void> submit() async {
                  if (loading ||
                      submitting ||
                      successResult != null ||
                      status?.checkedInToday == true) {
                    return;
                  }

                  setState(() {
                    submitting = true;
                    error = null;
                  });

                  try {
                    // 再向后端确认一次，避免页面状态过期后重复签到。
                    final latest = await MineApi.getCheckinStatus();
                    if (!dialogContext.mounted) return;

                    if (latest.checkedInToday) {
                      setState(() {
                        status = latest;
                        submitting = false;
                      });
                      return;
                    }

                    final result = await MineApi.dailyCheckin();
                    if (!dialogContext.mounted) return;

                    // 签到成功后重新读取 /user/checkin/status，
                    // 不在前端伪造“今天已签到”或签到天数。
                    final refreshedStatus = await MineApi.getCheckinStatus();
                    if (!dialogContext.mounted) return;

                    setState(() {
                      successResult = result;
                      submitting = false;
                      status = refreshedStatus;
                    });
                  } on ApiException catch (e) {
                    if (!dialogContext.mounted) return;

                    // 如果后端明确告诉前端“今天已签到”，立刻重拉真实状态。
                    final isAlreadyChecked =
                        e.message.contains('已签到') || e.message.contains('明天再来');

                    if (isAlreadyChecked) {
                      try {
                        final latest = await MineApi.getCheckinStatus();
                        if (!dialogContext.mounted) return;
                        setState(() {
                          status = latest;
                          submitting = false;
                          error = null;
                        });
                        return;
                      } catch (_) {
                        // 状态刷新失败时，仍保留后端原始错误消息。
                      }
                    }

                    setState(() {
                      submitting = false;
                      error = e.message;
                    });
                  } catch (_) {
                    if (!dialogContext.mounted) return;
                    setState(() {
                      submitting = false;
                      error = '签到失败，请稍后重试';
                    });
                  }
                }

                final media = MediaQuery.of(context);
                final currentStatus = status;
                final checked = currentStatus?.checkedInToday == true;
                final result = successResult;

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 390),
                    child: Container(
                      width: media.size.width * 0.90,
                      margin: const EdgeInsets.symmetric(horizontal: 18),
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                      decoration: BoxDecoration(
                        color: background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: border),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.12),
                            blurRadius: 28,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: loading
                          ? SizedBox(
                              height: 190,
                              child: Center(
                                child: SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: DreamTheme.accent,
                                  ),
                                ),
                              ),
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '每日签到',
                                            style: TextStyle(
                                              color: textPrimary,
                                              fontSize: 18,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          SizedBox(height: 4),
                                          Text(
                                            '奖励与余额均以服务器实际返回为准',
                                            style: TextStyle(
                                              color: textSecondary,
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: submitting
                                          ? null
                                          : () => Navigator.of(dialogContext).pop(),
                                      style: TextButton.styleFrom(
                                        foregroundColor: textSecondary,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text(
                                        '关闭',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 15, 16, 15),
                                  decoration: BoxDecoration(
                                    color: fieldBackground,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: border),
                                  ),
                                  child: result != null
                                      ? Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  width: 28,
                                                  height: 28,
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                    color: themeGreen
                                                        .withOpacity(0.22),
                                                    borderRadius:
                                                        BorderRadius.circular(6),
                                                  ),
                                                  child: Icon(
                                                    LucideIcons.check,
                                                    size: 16,
                                                    color: DreamTheme.accent,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Text(
                                                  '签到成功',
                                                  style: TextStyle(
                                                    color: textPrimary,
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 14),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    '本次获得',
                                                    style: TextStyle(
                                                      color: textSecondary,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  '+${result.reward} 积分',
                                                  style: TextStyle(
                                                    color: textPrimary,
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (result.balance != null) ...[
                                              const SizedBox(height: 8),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '当前余额',
                                                      style: TextStyle(
                                                        color: textSecondary,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ),
                                                  Text(
                                                    '${result.balance}',
                                                    style: TextStyle(
                                                      color: textPrimary,
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        )
                                      : Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    checked
                                                        ? '今天已经签到'
                                                        : '今天还没有签到',
                                                    style: TextStyle(
                                                      color: textPrimary,
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Text(
                                                    '本月已签到 ${currentStatus?.days.length ?? 0} 天',
                                                    style: TextStyle(
                                                      color: textSecondary,
                                                      fontSize: 11.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (successResult?.balance != null)
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.end,
                                                children: [
                                                  Text(
                                                    '当前余额',
                                                    style: TextStyle(
                                                      color: textMuted,
                                                      fontSize: 10.5,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    '${successResult!.balance}',
                                                    style: TextStyle(
                                                      color: textPrimary,
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                          ],
                                        ),
                                ),
                                if (error != null) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: DreamTheme.error.withOpacity(.1),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      error!,
                                      style: const TextStyle(
                                        color: Color(0xFFE0554A),
                                        fontSize: 11.5,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                Material(
                                  color: result != null
                                      ? DreamTheme.accent.withOpacity(.14)
                                      : checked
                                          ? DreamTheme.field
                                          : submitting
                                              ? themeGreen.withOpacity(0.5)
                                              : themeGreen,
                                  borderRadius: BorderRadius.circular(8),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: result != null
                                        ? () => Navigator.of(dialogContext)
                                            .pop(result)
                                        : (!checked && !submitting)
                                            ? submit
                                            : null,
                                    child: SizedBox(
                                      height: 48,
                                      child: Center(
                                        child: Text(
                                          result != null
                                              ? '完成'
                                              : checked
                                                  ? '今日已签到'
                                                  : submitting
                                                      ? '正在签到...'
                                                      : '立即签到',
                                          style: TextStyle(
                                            color: result != null
                                                ? DreamTheme.accent
                                                : checked
                                                    ? textMuted
                                                    : DreamTheme.onGreen,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
      transitionBuilder: (_, animation, __, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.98, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  static Future<bool> redeem(BuildContext context) async {
    final result = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: false,
      barrierLabel: '关闭',
      barrierColor: DreamTheme.scrim,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, __) {
        return const _RedeemDialog();
      },
      transitionBuilder: (_, animation, __, child) {
        return FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
          ),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.985, end: 1.0).animate(
              CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              ),
            ),
            child: child,
          ),
        );
      },
    );

    return result == true;
  }

  static Future<void> announcements(
    BuildContext context, {
    Future<List<MineAnnouncement>> Function() load = MineApi.getAnnouncements,
  }) async {
    var request = load();
    int open = 0;
    await showDialog<void>(
      context: context,
      barrierColor: DreamTheme.scrim,
      builder: (dialogContext) => Dialog(
        backgroundColor: DreamTheme.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: MediaQuery.sizeOf(dialogContext).height * .8,
          ),
          child: StatefulBuilder(
            builder: (context, update) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 12, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '系统公告',
                            style: TextStyle(
                              fontWeight: FontWeight.w700, letterSpacing: 1.1,
                              fontSize: 24,
                              color: DreamTheme.text,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.pop(dialogContext),
                          icon: Icon(
                            LucideIcons.x,
                            color: DreamTheme.muted,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: DreamTheme.line),
                  Flexible(
                    child: FutureBuilder<List<MineAnnouncement>>(
                      future: request,
                      builder: (context, snapshot) {
                        Widget status(Widget child) => SingleChildScrollView(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Center(child: child),
                          ),
                        );
                        if (snapshot.connectionState != ConnectionState.done) {
                          return status(
                            SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: DreamTheme.accent,
                              ),
                            ),
                          );
                        }
                        if (snapshot.hasError) {
                          return status(
                            TextButton.icon(
                              onPressed: () => update(() {
                                request = load();
                                open = 0;
                              }),
                              style: TextButton.styleFrom(
                                foregroundColor: DreamTheme.accent,
                              ),
                              icon: const Icon(LucideIcons.refreshCw, size: 15),
                              label: const Text('加载失败，点击重试'),
                            ),
                          );
                        }
                        final items =
                            snapshot.data ?? const <MineAnnouncement>[];
                        if (items.isEmpty)
                          return status(
                            Text(
                              '暂无公告',
                              style: TextStyle(color: DreamTheme.muted),
                            ),
                          );
                        return ListView.separated(
                          padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
                          shrinkWrap: true,
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              Divider(height: 1, color: DreamTheme.line),
                          itemBuilder: (_, index) {
                            final item = items[index];
                            final expanded = open == index;
                            final date = item.createdAt
                                .split(RegExp(r'[T ]'))
                                .first;
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                InkWell(
                                  onTap: () => update(
                                    () => open = expanded ? -1 : index,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 16,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (date.isNotEmpty)
                                                Text(
                                                  date,
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    letterSpacing: .5,
                                                    color: DreamTheme.muted,
                                                  ),
                                                ),
                                              const SizedBox(height: 5),
                                              Text(
                                                item.title,
                                                maxLines: expanded ? null : 2,
                                                overflow: expanded
                                                    ? null
                                                    : TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: DreamTheme.ink,
                                                  fontSize: 16,
                                                  height: 1.4,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        AnimatedRotation(
                                          turns: expanded ? .5 : 0,
                                          duration: const Duration(
                                            milliseconds: 180,
                                          ),
                                          child: Icon(
                                            LucideIcons.chevronDown,
                                            size: 17,
                                            color: DreamTheme.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                AnimatedSize(
                                  duration: const Duration(milliseconds: 180),
                                  alignment: Alignment.topLeft,
                                  child: expanded
                                      ? Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 20,
                                          ),
                                          child: SelectableText(
                                            item.content.isEmpty
                                                ? '暂无详细内容'
                                                : item.content,
                                            style: TextStyle(
                                              fontSize: 14,
                                              height: 1.85,
                                              color: DreamTheme.text
                                                  .withOpacity(.85),
                                            ),
                                          ),
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  static Future<bool> feedback(BuildContext context) async {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    var loading = false;
    var successMode = false;
    String? error;

    final result = await _showForm<bool>(
      context,
      title: '问题反馈',
      builder: (dialogContext, setState) {
        Future<void> submit() async {
          final title = titleController.text.trim();
          final content = contentController.text.trim();
          if (loading || successMode) return;
          if (title.isEmpty || content.isEmpty) {
            setState(() => error = '请填写标题和详细描述');
            return;
          }

          setState(() {
            loading = true;
            error = null;
          });
          try {
            await MineApi.submitFeedback(
              title: title,
              content: content,
            );
            if (!dialogContext.mounted) return;
            setState(() {
              loading = false;
              successMode = true;
            });
            await Future.delayed(const Duration(milliseconds: 800));
            if (dialogContext.mounted) {
              Navigator.of(dialogContext).pop(true);
            }
          } on ApiException catch (e) {
            if (!dialogContext.mounted) return;
            setState(() {
              loading = false;
              error = e.message;
            });
          } catch (_) {
            if (!dialogContext.mounted) return;
            setState(() {
              loading = false;
              error = '发送失败，请重试';
            });
          }
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _formInput(
              controller: titleController,
              hint: '请概括您遇到的问题',
              enabled: !successMode,
            ),
            const SizedBox(height: 12),
            _formInput(
              controller: contentController,
              hint: '请提供更多细节描述...',
              maxLines: 5,
              enabled: !successMode,
            ),
            if (error != null) ...[
              const SizedBox(height: 12),
              _formError(error!),
            ],
            const SizedBox(height: 20),
            _formButton(
              label: successMode ? '提交成功' : (loading ? '提交中...' : '确认提交'),
              enabled: !loading && !successMode,
              onTap: submit,
            ),
          ],
        );
      },
    );

    titleController.dispose();
    contentController.dispose();
    return result == true;
  }

  /// 手机端退出登录确认：使用统一的浅色主题弹窗。
  static Future<bool> confirmLogout(BuildContext context) async {
    return await _showForm<bool>(
          context,
          title: '退出登录',
          builder: (dialogContext, setState) {
            // 改用更深的文字颜色，代替原本太淡的 textSecondary
            final textPrimary = DreamTheme.ink;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '确定要退出当前账号吗？',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textPrimary, // 颜色加深
                    fontSize: 14,       // 字号从 13 调到 14
                    fontWeight: FontWeight.w500, // 增加一点字重
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24), // 间距稍微拉开一点
                _formButton(
                  label: '确认退出',
                  enabled: true,
                  danger: true,
                  onTap: () => Navigator.of(dialogContext).pop(true),
                ),
              ],
            );
          },
        ) ==
        true;
  }

  static Future<void> apiSettingsPending(BuildContext context) async {
    await NovelSettingsService.loadBehaviorModel();
    if (!context.mounted) return;
    // 移除了 baseUrlController 和 modelController，只保留 Key 的输入
    final apiKeyController = TextEditingController();

    // 平台与模型清单由后端（/model-config 的 presets）下发，前端不再写死
    var presets = <ProviderPreset>[];

    ModelConfigSnapshot? config;
    var loading = true;
    var loadStarted = false;
    var enableOwnKey = false;
    var toggling = false;
    var saving = false;
    var successMode = false;
    String? errorText;
    
    // 主界面的模型切换相关
    var selectedModelId = '';
    var models = <ModelOption>[];

    // 自定义 API 面板的平台和模型状态
    String selectedProviderId = '';
    String selectedProviderModel = '';
    var fetchingModels = false;
    var fetchedModels = <String>[]; // 向平台实时拉取到的模型（空 = 使用后端预设）

    ProviderPreset? currentPreset() {
      for (final item in presets) {
        if (item.id == selectedProviderId) return item;
      }
      return null;
    }

    String modelNameFor(String id) {
      if (id.trim().isEmpty) return '未配置';
      for (final item in models) {
        if (item.id == id) return item.name;
      }
      final parts = id.split('/');
      return parts.isEmpty ? id : parts.last;
    }

    var obscureApiKey = true;

    await _showSettings<void>(
      context,
      title: 'API 设置',
      subtitle: '默认模型节点与自定义密钥',
      maxWidth: 420,
      builder: (dialogContext, setState) {
        if (!loadStarted) {
          loadStarted = true;
          Future<void>(() async {
            try {
              final next = await ModelConfigApi.getConfig();
              if (!dialogContext.mounted) return;
              setState(() {
                config = next;
                enableOwnKey = next.enableOwnKey;
                selectedModelId = next.scenePreferences['novel'] ?? '';
                models = next.models;
                apiKeyController.text = next.customApi.apiKey;
                presets = next.presets;

                // 优先用后端保存的 provider；旧数据没有 provider 时用 baseUrl 反推
                String normalizeUrl(String url) =>
                    url.trim().replaceAll(RegExp(r'/+$'), '');
                final savedProvider = next.customApi.provider.trim();
                final savedUrl = normalizeUrl(next.customApi.baseUrl);
                ProviderPreset? matched;
                for (final item in presets) {
                  if (item.id == savedProvider) {
                    matched = item;
                    break;
                  }
                }
                if (matched == null && savedUrl.isNotEmpty) {
                  for (final item in presets) {
                    if (normalizeUrl(item.baseUrl) == savedUrl) {
                      matched = item;
                      break;
                    }
                  }
                }
                matched ??= presets.isNotEmpty ? presets.first : null;
                selectedProviderId = matched?.id ?? '';

                // 优先保留用户已保存的模型，否则取该平台第一个推荐模型
                final savedModel = next.customApi.modelName.trim();
                if (savedModel.isNotEmpty) {
                  selectedProviderModel = savedModel;
                } else if (matched != null && matched.models.isNotEmpty) {
                  selectedProviderModel = matched.models.first;
                }
                if (presets.isEmpty) {
                  errorText = '平台列表加载失败，请稍后重试';
                }

                loading = false;
              });
            } on ApiException catch (e) {
              if (!dialogContext.mounted) return;
              setState(() {
                loading = false;
                errorText = e.message;
              });
            } catch (_) {
              if (!dialogContext.mounted) return;
              setState(() {
                loading = false;
                errorText = '配置获取失败';
              });
            }
          });
        }

        // 选择系统预设节点的逻辑（未开启自定义时）
        Future<void> chooseModel() async {
          if (enableOwnKey || models.isEmpty) return;
          final selected = await _pickModel(
            dialogContext,
            title: '选择系统模型节点',
            models: models,
            currentId: selectedModelId,
          );
          if (!dialogContext.mounted || selected == null) return;
          try {
            await ModelConfigApi.updateScenePreference('novel', selected.id);
            if (!dialogContext.mounted) return;
            setState(() {
              selectedModelId = selected.id;
              errorText = null;
            });
          } on ApiException catch (e) {
            if (!dialogContext.mounted) return;
            setState(() => errorText = e.message);
          } catch (_) {
            if (!dialogContext.mounted) return;
            setState(() => errorText = '保存异常');
          }
        }

        // 自定义 API - 选择平台（列表来自后端）
        Future<void> chooseProvider() async {
          if (presets.isEmpty) return;
          final providers = presets
              .map((item) => ModelOption(id: item.id, name: item.label))
              .toList();
          final selected = await _pickModel(
            dialogContext,
            title: '选择大模型平台',
            models: providers,
            currentId: selectedProviderId,
          );
          if (selected != null && dialogContext.mounted) {
            setState(() {
              selectedProviderId = selected.id;
              fetchedModels = <String>[];
              // 切换平台后，默认选中该平台的第一个推荐模型
              final preset = currentPreset();
              selectedProviderModel =
                  (preset != null && preset.models.isNotEmpty)
                      ? preset.models.first
                      : '';
              errorText = null;
            });
          }
        }

        // 自定义 API - 选择具体模型
        Future<void> chooseProviderModel() async {
          final preset = currentPreset();
          if (preset == null || fetchingModels) return;

          // 已填 Key 时向平台实时拉取该 Key 可用的模型；失败则回落后端预设
          final key = apiKeyController.text.trim();
          if (fetchedModels.isEmpty && key.isNotEmpty) {
            setState(() => fetchingModels = true);
            var list = const <String>[];
            try {
              list = await ModelConfigApi.listProviderModels(
                apiKey: key,
                baseUrl: preset.baseUrl,
              );
            } catch (_) {}
            if (!dialogContext.mounted) return;
            setState(() {
              fetchedModels = list;
              fetchingModels = false;
            });
          }

          final names = <String>[
            ...(fetchedModels.isNotEmpty ? fetchedModels : preset.models),
          ];
          if (selectedProviderModel.isNotEmpty &&
              !names.contains(selectedProviderModel)) {
            names.insert(0, selectedProviderModel);
          }
          final selected = await _pickModel(
            dialogContext,
            title: '选择模型版本',
            models: names.map((m) => ModelOption(id: m, name: m)).toList(),
            currentId: selectedProviderModel,
          );
          if (selected != null && dialogContext.mounted) {
            setState(() {
              selectedProviderModel = selected.id;
              errorText = null;
            });
          }
        }

        Future<void> toggleOwnKey(bool value) async {
          if (toggling) return;
          final previous = enableOwnKey;
          setState(() {
            toggling = true;
            enableOwnKey = value;
            errorText = null;
          });
          try {
            await ModelConfigApi.toggleOwnKey(value);
          } on ApiException catch (e) {
            if (!dialogContext.mounted) return;
            setState(() {
              enableOwnKey = previous;
              errorText = e.message;
            });
          } catch (_) {
            if (!dialogContext.mounted) return;
            setState(() {
              enableOwnKey = previous;
              errorText = '操作失败';
            });
          } finally {
            if (dialogContext.mounted) {
              setState(() => toggling = false);
            }
          }
        }

        Future<void> saveCustomApi() async {
          if (!enableOwnKey || saving || successMode) return;
          final apiKey = apiKeyController.text.trim();

          // URL 来自后端下发的平台预设，模型来自选择，用户只需要填 Key
          final preset = currentPreset();
          if (preset == null) {
            setState(() => errorText = '平台列表未加载，请稍后重试');
            return;
          }
          final baseUrl = preset.baseUrl;
          final modelName = selectedProviderModel.trim();

          if (apiKey.isEmpty) {
            setState(() => errorText = '请填写接口密钥 (API Key)');
            return;
          }
          if (modelName.isEmpty) {
            setState(() => errorText = '请选择模型');
            return;
          }

          setState(() {
            saving = true;
            errorText = null;
          });

          try {
            // 测试连接时传入匹配的完整参数
            final ok = await ModelConfigApi.testConnection(
              apiKey: apiKey,
              baseUrl: baseUrl,
              modelName: modelName,
            );
            if (!ok) {
              if (!dialogContext.mounted) return;
              setState(() {
                saving = false;
                errorText = '节点验证未通过，请检查 Key 是否有效';
              });
              return;
            }
            await ModelConfigApi.saveCustomApi(
              apiKey: apiKey,
              baseUrl: baseUrl,
              modelName: modelName,
              provider: preset.id,
            );
            if (!dialogContext.mounted) return;
            setState(() {
              saving = false;
              successMode = true;
            });
            await Future.delayed(const Duration(milliseconds: 1000));
            if (dialogContext.mounted) {
              setState(() => successMode = false);
            }
          } on ApiException catch (e) {
            if (!dialogContext.mounted) return;
            setState(() {
              saving = false;
              errorText = e.message;
            });
          } catch (_) {
            if (!dialogContext.mounted) return;
            setState(() {
              saving = false;
              errorText = '网络连接失败';
            });
          }
        }

        final accentGreen = DreamTheme.accent;
        final cardSurface = DreamTheme.field;
        final textPrimary = DreamTheme.ink;
        final textSecondary = DreamTheme.muted;
        final textMuted = DreamTheme.muted;
        final dividerColor = DreamTheme.ink.withOpacity(0.06);

        Widget buildRowSelector({
          required String title,
          required String value,
          required VoidCallback onTap,
        }) {
          return InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
              child: Row(
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    LucideIcons.chevronRight,
                    size: 15,
                    color: textMuted,
                  ),
                ],
              ),
            ),
          );
        }

        if (loading) {
          return SizedBox(
            height: 180,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: accentGreen,
              ),
            ),
          );
        }

        if (config == null && errorText != null) {
          return SizedBox(
            height: 120,
            child: Center(
              child: Text(
                errorText!,
                style: TextStyle(
                  color: textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
          );
        }

        final currentModelName = modelNameFor(selectedModelId);

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // iOS 分组卡片：默认模型 + 自定义开关，无多余边框
            Container(
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(14),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: enableOwnKey ? null : chooseModel,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(15, 14, 13, 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '系统默认模型',
                                    style: TextStyle(
                                      color: enableOwnKey
                                          ? textSecondary
                                          : textPrimary,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      if (!enableOwnKey) ...[
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            color: accentGreen,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Expanded(
                                        child: Text(
                                          enableOwnKey
                                              ? '已切至自定义接口'
                                              : currentModelName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: enableOwnKey
                                                ? textMuted
                                                : accentGreen,
                                            fontSize: 12,
                                            fontWeight: enableOwnKey
                                                ? FontWeight.w400
                                                : FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (!enableOwnKey)
                              Icon(
                                LucideIcons.chevronRight,
                                size: 16,
                                color: textMuted,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Divider(height: 0.5, thickness: 0.5, color: dividerColor),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(15, 11, 13, 11),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '自定义 API',
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                '使用自有大模型密钥',
                                style: TextStyle(
                                  color: textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Transform.scale(
                          scale: 0.88,
                          child: CupertinoSwitch(
                            value: enableOwnKey,
                            onChanged: toggling ? null : toggleOwnKey,
                            activeTrackColor: accentGreen,
                            inactiveTrackColor: DreamTheme.ink.withOpacity(0.14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: enableOwnKey
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: cardSurface,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Material(
                              color: Colors.transparent,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  buildRowSelector(
                                    title: '平台',
                                    value: currentPreset()?.label ?? '加载中...',
                                    onTap: (saving || successMode)
                                        ? () {}
                                        : chooseProvider,
                                  ),
                                  Divider(
                                    height: 0.5,
                                    thickness: 0.5,
                                    color: dividerColor,
                                  ),
                                  buildRowSelector(
                                    title: '模型',
                                    value: fetchingModels
                                        ? '正在获取...'
                                        : (selectedProviderModel.isEmpty
                                            ? '请选择'
                                            : selectedProviderModel),
                                    onTap: (saving || successMode)
                                        ? () {}
                                        : chooseProviderModel,
                                  ),
                                  Divider(
                                    height: 0.5,
                                    thickness: 0.5,
                                    color: dividerColor,
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      15,
                                      4,
                                      8,
                                      4,
                                    ),
                                    child: Row(
                                      children: [
                                        Text(
                                          '密钥',
                                          style: TextStyle(
                                            color: textSecondary,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: TextField(
                                            controller: apiKeyController,
                                            enabled: !saving && !successMode,
                                            obscureText: obscureApiKey,
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              color: textPrimary,
                                              fontSize: 13.5,
                                            ),
                                            cursorColor: accentGreen,
                                            decoration: InputDecoration(
                                              isDense: true,
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 11,
                                              ),
                                              border: InputBorder.none,
                                              hintText: (currentPreset()
                                                              ?.keyHint ??
                                                          '')
                                                      .isEmpty
                                                  ? '输入 API Key'
                                                  : currentPreset()!.keyHint,
                                              hintStyle: TextStyle(
                                                color: textMuted,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          onPressed: () => setState(
                                            () => obscureApiKey = !obscureApiKey,
                                          ),
                                          icon: Icon(
                                            obscureApiKey
                                                ? LucideIcons.eyeOff
                                                : LucideIcons.eye,
                                            size: 15,
                                            color: textMuted,
                                          ),
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 32,
                                            minHeight: 32,
                                          ),
                                          tooltip:
                                              obscureApiKey ? '显示密钥' : '隐藏密钥',
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 46,
                            child: ElevatedButton(
                              onPressed: (saving || successMode)
                                  ? null
                                  : saveCustomApi,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: DreamTheme.green,
                                disabledBackgroundColor: successMode
                                    ? DreamTheme.green.withOpacity(0.88)
                                    : DreamTheme.green.withOpacity(0.35),
                                foregroundColor: const Color(0xFF070A07),
                                disabledForegroundColor: const Color(0xFF070A07),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (saving) ...[
                                    const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFF070A07),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                  ] else if (successMode) ...[
                                    const Icon(
                                      LucideIcons.check,
                                      size: 16,
                                      color: Color(0xFF070A07),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    successMode
                                        ? '保存成功'
                                        : (saving ? '正在验证...' : '验证并保存'),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            if (errorText != null) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF453A).withOpacity(0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.alertCircle,
                      size: 15,
                      color: Color(0xFFFF6961),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        errorText!,
                        style: TextStyle(
                          color: DreamTheme.error,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const BehaviorModelPicker(),
            ),
          ],
        );
      },
    );

    // 回收唯一保留的 Key 控制器
    apiKeyController.dispose();
  }

  static Future<ModelOption?> _pickModel(
    BuildContext context, {
    required String title,
    required List<ModelOption> models,
    required String currentId,
  }) {
    return _showSettings<ModelOption>(
      context,
      title: title,
      maxWidth: 400,
      builder: (dialogContext, setState) {
        final accentGreen = DreamTheme.accent;
        final cardSurface = DreamTheme.field;
        final textPrimary = DreamTheme.ink;
        final textSecondary = DreamTheme.muted;

        if (models.isEmpty) {
          return SizedBox(
            height: 110,
            child: Center(
              child: Text(
                '暂无可用模型',
                style: TextStyle(
                  color: textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
          );
        }

        return ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: Container(
            decoration: BoxDecoration(
              color: cardSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            clipBehavior: Clip.antiAlias,
            child: ListView.separated(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: models.length,
              separatorBuilder: (_, __) => Divider(
                height: 0.5,
                thickness: 0.5,
                color: DreamTheme.ink.withOpacity(0.06),
              ),
              itemBuilder: (_, index) {
                final item = models[index];
                final selected = item.id == currentId;

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => Navigator.of(dialogContext).pop(item),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: selected ? accentGreen : textPrimary,
                                fontSize: 13.5,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(
                              LucideIcons.check,
                              size: 16,
                              color: accentGreen,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  static Future<T?> _showSettings<T>(
    BuildContext context, {
    required String title,
    String? subtitle,
    required Widget Function(
      BuildContext context,
      StateSetter setState,
    ) builder,
    double maxWidth = 420,
  }) {
    final background = DreamTheme.panel;
    final textPrimary = DreamTheme.ink;
    final textSecondary = DreamTheme.muted;

    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭',
      barrierColor: DreamTheme.scrim,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.transparent,
          child: SafeArea(
            child: StatefulBuilder(
              builder: (context, setState) {
                final media = MediaQuery.of(context);
                final keyboard = media.viewInsets.bottom;
                final isLandscape = media.size.width > media.size.height;
                final isKeyboardVisible = keyboard > 0;

                return AnimatedPadding(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.fromLTRB(
                    18,
                    (isLandscape && isKeyboardVisible) ? 8 : 20,
                    18,
                    (isLandscape && isKeyboardVisible)
                        ? keyboard + 8
                        : 20 + keyboard,
                  ),
                  child: Align(
                    alignment: (isLandscape && isKeyboardVisible)
                        ? Alignment.topCenter
                        : Alignment.center,
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: maxWidth,
                          maxHeight: isLandscape
                              ? media.size.height * 0.95
                              : media.size.height * 0.84,
                        ),
                        child: Container(
                          width: media.size.width * 0.90,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: DreamTheme.ink.withOpacity(0.08),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.55),
                                blurRadius: 36,
                                offset: const Offset(0, 16),
                              ),
                            ],
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            title,
                                            style: TextStyle(
                                              color: textPrimary,
                                              fontSize: 17,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          if (subtitle != null &&
                                              subtitle.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              subtitle,
                                              style: TextStyle(
                                                color: textSecondary,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    Material(
                                      color: DreamTheme.field,
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        onTap: () => Navigator.of(
                                          dialogContext,
                                        ).pop(),
                                        customBorder: const CircleBorder(),
                                        child: Padding(
                                          padding: EdgeInsets.all(7),
                                          child: Icon(
                                            LucideIcons.x,
                                            size: 15,
                                            color: textSecondary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                builder(dialogContext, setState),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
      transitionBuilder: (_, animation, __, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        );
      },
    );
  }

  static Future<T?> _showForm<T>(
    BuildContext context, {
    required String title,
    required Widget Function(
      BuildContext context,
      StateSetter setState,
    ) builder,
    double maxWidth = 380,
  }) {
    final background = DreamTheme.panel;
    final textPrimary = DreamTheme.ink;
    final textSecondary = DreamTheme.muted;

    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭',
      barrierColor: DreamTheme.scrim,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, __) {
        return Material(
          color: Colors.transparent,
          child: SafeArea(
            child: StatefulBuilder(
              builder: (context, setState) {
                final media = MediaQuery.of(context);
                final keyboard = media.viewInsets.bottom;
                
                // 判断是否为横屏以及键盘是否弹出
                final isLandscape = media.size.width > media.size.height;
                final isKeyboardVisible = keyboard > 0;

                return AnimatedPadding(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.fromLTRB(
                    18,
                    (isLandscape && isKeyboardVisible) ? 8 : 20,
                    18,
                    (isLandscape && isKeyboardVisible) ? keyboard + 8 : 20 + keyboard,
                  ),
                  // 横屏且键盘弹出时，改为顶部对齐，防止被强行顶出屏幕
                  child: Align(
                    alignment: (isLandscape && isKeyboardVisible) 
                        ? Alignment.topCenter 
                        : Alignment.center,
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: maxWidth,
                          // 横屏时放宽最大高度限制，让内部 ScrollView 充分发挥作用
                          maxHeight: isLandscape 
                              ? media.size.height * 0.95 
                              : media.size.height * 0.82,
                        ),
                        child: Container(
                          width: media.size.width * 0.88,
                          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                          decoration: BoxDecoration(
                            color: background,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.08),
                                blurRadius: 24,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: SingleChildScrollView(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        title,
                                        style: TextStyle(
                                          color: textPrimary,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(dialogContext).pop(),
                                      style: TextButton.styleFrom(
                                        foregroundColor: textSecondary,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 4,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: const Text(
                                        '关闭',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                builder(dialogContext, setState),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
      transitionBuilder: (_, animation, __, child) {
        return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.985, end: 1.0).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            ),
            child: child,
          ),
        );
      },
    );
  }

  static Widget _formInput({
    required TextEditingController controller,
    required String hint,
    bool autofocus = false,
    bool enabled = true,
    bool obscureText = false,
    int maxLines = 1,
  }) {
    final textPrimary = DreamTheme.ink;
    final textMuted = DreamTheme.muted;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: DreamTheme.field,
        borderRadius: BorderRadius.circular(8),
      ),
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        enabled: enabled,
        obscureText: obscureText,
        maxLines: obscureText ? 1 : maxLines,
        minLines: maxLines > 1 ? 4 : 1,
        textAlignVertical:
            maxLines == 1 ? TextAlignVertical.center : TextAlignVertical.top,
        cursorColor: DreamTheme.accent,
        style: TextStyle(
          color: textPrimary,
          fontSize: 13.5,
          height: 1.5,
        ),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.zero,
          hintStyle: TextStyle(
            color: textMuted,
            fontSize: 13,
          ),
          border: InputBorder.none,
        ).copyWith(hintText: hint),
      ),
    );
  }

  static Widget _formButton({
    required String label,
    required bool enabled,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    // 提升背景和文字的对比度
    final background = danger
        ? DreamTheme.error.withOpacity(.1) // 干净明亮的浅红背景
        : enabled
            ? DreamTheme.green
            : DreamTheme.field;
    final foreground = danger
        ? DreamTheme.error // 高对比度的深红色，非常清晰
        : enabled
            ? const Color(0xFF263026)
            : DreamTheme.muted;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: foreground,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  static Widget _formError(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: DreamTheme.error.withOpacity(.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        message,
        style: TextStyle(
          color: DreamTheme.error,
          fontSize: 12,
          height: 1.4,
        ),
      ),
    );
  }
}


class _RedeemDialog extends StatefulWidget {
  const _RedeemDialog();

  @override
  State<_RedeemDialog> createState() => _RedeemDialogState();
}

class _RedeemDialogState extends State<_RedeemDialog> {
  final TextEditingController _controller = TextEditingController();

  bool _loading = false;
  bool _successMode = false;
  String? _error;

  static Color get _background => DreamTheme.panel;
  static Color get _fieldBackground => DreamTheme.field;
  static Color get _textPrimary => DreamTheme.ink;
  static Color get _textSecondary => DreamTheme.muted;
  static Color get _textMuted => DreamTheme.muted;
  static const Color _themeGreen = DreamTheme.green;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _controller.text.trim();
    if (code.isEmpty || _loading || _successMode) return;

    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await MineApi.redeemCode(code);
      if (!mounted) return;

      // 兑换成功后立即关闭弹窗。
      // 外层收到 true 后会使用现有 AppNotice.success 显示成功通知。
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _error = '激活失败，请稍后重试';
      });
    }
  }

  void _close() {
    if (_loading) return;

    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    final width = media.size.width;

    // 新增：判断横屏和键盘状态
    final isLandscape = media.size.width > media.size.height;
    final isKeyboardVisible = keyboard > 0;

    return PopScope(
      canPop: !_loading,
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            // 动态 Padding：横屏且键盘弹出时减小顶部间距
            padding: EdgeInsets.fromLTRB(
              18,
              (isLandscape && isKeyboardVisible) ? 8 : 20,
              18,
              (isLandscape && isKeyboardVisible) ? keyboard + 8 : 20 + keyboard,
            ),
            // 放弃 Center，改为动态 Align
            child: Align(
              alignment: (isLandscape && isKeyboardVisible) 
                  ? Alignment.topCenter 
                  : Alignment.center,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  // 横屏下加上 maxHeight 限制，确保超长时 ScrollView 能生效
                  constraints: BoxConstraints(
                    maxWidth: 420,
                    maxHeight: isLandscape 
                        ? media.size.height * 0.95 
                        : double.infinity,
                  ),
                  child: Container(
                    width: width * 0.90,
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                    decoration: BoxDecoration(
                      color: _background,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.08),
                          blurRadius: 24,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '激活码',
                                style: TextStyle(
                                  color: _textPrimary,
                                  fontWeight: FontWeight.w700, letterSpacing: 1.1,
                                  fontSize: 23,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _loading ? null : _close,
                              style: TextButton.styleFrom(
                                foregroundColor: _textSecondary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                '关闭',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Container(
                          height: 50,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: _fieldBackground,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: TextField(
                            controller: _controller,
                            autofocus: true,
                            enabled: !_loading && !_successMode,
                            cursorColor: DreamTheme.accent,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submit(),
                            style: TextStyle(
                              color: _textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.3,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              hintText: '请输入激活码',
                              hintStyle: TextStyle(
                                color: _textMuted,
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                              ),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: DreamTheme.error.withOpacity(.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: DreamTheme.error,
                                fontSize: 11.5,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Material(
                          color: _successMode
                              ? DreamTheme.accent.withOpacity(.14)
                              : _loading
                                  ? _themeGreen.withOpacity(0.50)
                                  : _themeGreen,
                          borderRadius: BorderRadius.circular(8),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap:
                                (!_loading && !_successMode) ? _submit : null,
                            child: SizedBox(
                              height: 48,
                              child: Center(
                                child: Text(
                                  _successMode
                                      ? '激活成功'
                                      : _loading
                                          ? '正在激活...'
                                          : '激活',
                                  style: TextStyle(
                                    color: _successMode ? DreamTheme.accent : DreamTheme.onGreen,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}