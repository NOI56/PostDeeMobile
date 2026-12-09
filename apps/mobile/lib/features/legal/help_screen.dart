import 'package:flutter/material.dart';

import '../../core/network/postdee_api_client.dart' show FreeWelcome;
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'support_page_parts.dart';

class HelpQuestion {
  const HelpQuestion({required this.question, required this.answer});

  final SupportText question;
  final SupportText answer;
}

const _welcomePosts = FreeWelcome.defaultPostUnits;
const _welcomeCaptions = FreeWelcome.defaultAiCaptions;
const _welcomeDays = FreeWelcome.defaultDays;

/// The Help page copy. This is the single source for the text the page shows.
class HelpContent {
  const HelpContent._();

  static const title = SupportText('ช่วยเหลือ', 'Help');

  static const gettingStarted = SupportText('เริ่มต้นใช้งาน', 'Getting started');
  // Numbered on screen, so it follows the order Create post asks for them.
  static const steps = [
    SupportText(
        'เลือกช่องทางที่จะโพสต์', 'Select the channels you want to post to.'),
    SupportText(
        'เลือกคลิปที่ต้องการโพสต์', 'Choose the video you want to post.'),
    SupportText('โพสต์ทันที หรือ ตั้งเวลาไว้ในปฏิทิน',
        'Post now or schedule your post in the calendar.'),
  ];

  static const faqTitle = SupportText('คำถามที่พบบ่อย', 'Frequently asked questions');
  static const faq = [
    // The free plan's one-time welcome credits (owner decision 2026-12-07).
    HelpQuestion(
      question: SupportText('เครดิตฟรีคิดอย่างไร?',
          'How do the free credits work?'),
      answer: SupportText(
        'ยืนยันเบอร์โทรแล้วรับ $_welcomePosts เครดิตโพสต์และ '
            '$_welcomeCaptions เครดิตแคปชั่น AI ครั้งเดียว ใช้ได้ '
            '$_welcomeDays วันนับจากวันที่รับ ที่เหลือจะหมดอายุและไม่เติมใหม่ทุกเดือน '
            'หนึ่งเบอร์รับได้ครั้งเดียว อยากโพสต์ต่อให้สมัครแพ็กเกจ '
            'ส่ง 1 ช่องทางใช้ 1 เครดิตโพสต์',
        'Verify your phone number to get $_welcomePosts post credits and '
            '$_welcomeCaptions AI caption credits, once. They last '
            '$_welcomeDays days from the day you get them. Whatever is left '
            'then expires, and nothing refills each month. Each phone number '
            'gets them only once. To keep posting, subscribe to a plan. Each '
            'channel uses 1 post credit.',
      ),
    ),
    HelpQuestion(
      question: SupportText('ตั้งเวลาโพสต์ได้ไหม?', 'Can I schedule posts?'),
      answer: SupportText(
        'ได้ เมื่อใช้แพ็กเกจแบบชำระเงิน: Starter ตั้งล่วงหน้าได้ 10 วัน · '
            'Pro 15 วัน · Business 30 วัน (Basic ตั้งเวลาไม่ได้)',
        'Yes, on a paid plan: Starter up to 10 days ahead, Pro up to 15 days '
            'and Business up to 30 days. Basic cannot schedule.',
      ),
    ),
    // Matches the 7-day file deletion in the in-app privacy summary.
    HelpQuestion(
      question: SupportText('ทำไมดูคลิปของโพสต์เก่าในแอปไม่ได้?',
          "Why can't I watch an older post's video in the app?"),
      answer: SupportText(
        'PostDee ลบสำเนาคลิปและหน้าปกของโพสต์ประมาณ 7 วันหลังโพสต์เสร็จ '
            'คลิปบนช่องทางที่โพสต์แล้วยังอยู่ตามเดิม '
            'ถ้าต้องการโพสต์อีกครั้ง ให้เลือกคลิปจากเครื่องของคุณ',
        "PostDee deletes its copy of a post's video and cover about 7 days "
            'after the post finished. The video on the channels you posted '
            'to stays there. To post again, choose the video from your phone.',
      ),
    ),
  ];

  static const contactTitle = SupportText('ติดต่อทีมงาน', 'Contact the team');
  static const emailLine = SupportText(
      'หรืออีเมล $postDeeSupportEmail', 'Or email $postDeeSupportEmail');
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({this.onContactTeam, super.key});

  /// Opens the support chat. Without it the contact button is left out and
  /// only the email address is shown.
  final VoidCallback? onContactTeam;

  @override
  Widget build(BuildContext context) {
    return SupportPageScaffold(
      title: HelpContent.title.of(context),
      children: [
        SupportSectionLabel(HelpContent.gettingStarted.of(context)),
        SupportGroupCard(
          // Line the dividers up with the step text, past the number circle.
          dividerIndent: 53,
          rows: [
            for (var i = 0; i < HelpContent.steps.length; i += 1)
              _HelpStepRow(
                number: i + 1,
                text: HelpContent.steps[i].of(context),
              ),
          ],
        ),
        SupportSectionLabel(HelpContent.faqTitle.of(context)),
        SupportGroupCard(
          rows: [
            for (var i = 0; i < HelpContent.faq.length; i += 1)
              _HelpFaqRow(index: i, item: HelpContent.faq[i]),
          ],
        ),
        SupportSectionLabel(HelpContent.contactTitle.of(context)),
        if (onContactTeam != null) ...[
          SupportContactTeamButton(
            key: const ValueKey('help-contact-team'),
            onPressed: onContactTeam!,
          ),
          const SizedBox(height: AppTheme.spaceMd),
        ],
        SupportQuietLine(
          HelpContent.emailLine.of(context),
          key: const ValueKey('help-support-email'),
        ),
      ],
    );
  }
}

class _HelpStepRow extends StatelessWidget {
  const _HelpStepRow({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    // The circle grows with the text size so the number never spills out.
    final circle = MediaQuery.textScalerOf(context).scale(26);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      child: Row(
        children: [
          Container(
            width: circle,
            height: circle,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.mint,
              shape: BoxShape.circle,
            ),
            child: PostDeeBalancedWrap(child: Text(
              '$number',
              style: TextStyle(
                fontSize: AppTheme.fontLabel,
                fontWeight: FontWeight.w700,
                color: AppTheme.accentCyanInk,
              ),
            )),
          ),
          const SizedBox(width: AppTheme.spaceMd),
          Expanded(
            child: PostDeeBalancedWrap(child: Text(
              text,
              style: TextStyle(
                fontSize: AppTheme.fontBody,
                color: AppTheme.textPrimary,
              ),
            )),
          ),
        ],
      ),
    );
  }
}

class _HelpFaqRow extends StatefulWidget {
  const _HelpFaqRow({required this.index, required this.item});

  final int index;
  final HelpQuestion item;

  @override
  State<_HelpFaqRow> createState() => _HelpFaqRowState();
}

class _HelpFaqRowState extends State<_HelpFaqRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 200);
    final answer = _expanded
        ? Padding(
            padding: const EdgeInsets.fromLTRB(15, 0, 15, 14),
            child: PostDeeBalancedWrap(child: Text(
              widget.item.answer.of(context),
              key: ValueKey('help-faq-answer-${widget.index}'),
              style: AppTheme.labelText.copyWith(height: 1.6),
            )),
          )
        : const SizedBox(width: double.infinity);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          key: ValueKey('help-faq-${widget.index}'),
          container: true,
          button: true,
          expanded: _expanded,
          child: InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: PostDeeBalancedWrap(child: Text(
                        widget.item.question.of(context),
                        style: TextStyle(
                          fontSize: AppTheme.fontBody,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      )),
                    ),
                    const SizedBox(width: AppTheme.spaceSm),
                    AnimatedRotation(
                      turns: _expanded ? .5 : 0,
                      duration: duration,
                      curve: Curves.easeOutCubic,
                      child: ExcludeSemantics(
                        child: Icon(Icons.expand_more_rounded,
                            color: AppTheme.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // AnimatedSize cannot run with a zero duration, so reduced motion
        // swaps the answer in without it.
        if (reduceMotion)
          answer
        else
          AnimatedSize(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: answer,
          ),
      ],
    );
  }
}
