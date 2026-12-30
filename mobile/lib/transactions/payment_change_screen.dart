import 'package:material_ui/material_ui.dart';

import '../account/account_controller.dart';
import '../expenses/expense_form.dart';
import '../refueling/refueling_form.dart';
import '../refueling/refueling_models.dart' show money;
import 'payment_change_api.dart';
import 'payment_change_controller.dart';
import 'payment_change_models.dart';

class PaymentDetail extends StatefulWidget {
  const PaymentDetail({
    super.key,
    required this.account,
    required this.api,
    required this.payment,
    required this.name,
    required this.purchase,
    required this.onChanged,
    required this.onBack,
    this.notice,
  });

  final AccountController account;
  final PaymentChangeApi api;
  final PaymentSnapshot payment;
  final String name, purchase;
  final String? notice;
  final ValueChanged<ChangeOutcome> onChanged;
  final VoidCallback onBack;

  @override
  State<PaymentDetail> createState() => _PaymentDetailState();
}

class _PaymentDetailState extends State<PaymentDetail> {
  ChangeAction? action;

  void _exit(ChangeOutcome? outcome, PaymentSnapshot? detail) {
    if (outcome != null) {
      widget.onChanged(outcome);
    } else if (detail != null && detail.version != widget.payment.version) {
      widget.onChanged(ChangeOutcome.updatedElsewhere);
    } else {
      setState(() => action = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final payment = widget.payment;
    if (action != null) {
      return PaymentChangeScreen(
        account: widget.account,
        api: widget.api,
        payment: payment,
        name: widget.name,
        purchase: widget.purchase,
        deleting: action == ChangeAction.delete,
        onExit: _exit,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            '${widget.name} • ${payment.fuel ? 'Dolum' : 'Gider'} ayrıntısı',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 12),
        if (widget.notice case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        if (payment.fuel)
          FuelSummary(payment.input)
        else
          ExpenseSummary(payment.input),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => setState(() => action = ChangeAction.edit),
          child: const Text('Düzenle'),
        ),
        OutlinedButton(
          onPressed: () => setState(() => action = ChangeAction.delete),
          child: const Text('Sil'),
        ),
        TextButton(onPressed: widget.onBack, child: const Text('Listeye dön')),
      ],
    );
  }
}

class PaymentChangeScreen extends StatefulWidget {
  const PaymentChangeScreen({
    super.key,
    required this.account,
    required this.api,
    required this.payment,
    required this.name,
    required this.purchase,
    required this.deleting,
    required this.onExit,
  });

  final AccountController account;
  final PaymentChangeApi api;
  final PaymentSnapshot payment;
  final String name, purchase;
  final bool deleting;
  // Cancellation returns the most recent known detail, never an unsaved proposal.
  final void Function(ChangeOutcome? outcome, PaymentSnapshot? detail) onExit;

  @override
  State<PaymentChangeScreen> createState() => _PaymentChangeScreenState();
}

class _PaymentChangeScreenState extends State<PaymentChangeScreen> {
  late final c = PaymentChangeController(
    widget.account,
    widget.api,
    widget.payment,
  );
  bool leaving = false;

  @override
  void initState() {
    super.initState();
    c.addListener(_changed);
  }

  @override
  void dispose() {
    c.removeListener(_changed);
    c.dispose();
    super.dispose();
  }

  void _changed() {
    if (leaving) return;
    if (c.ended) {
      _exit();
      return;
    }
    setState(() {});
    if (!c.busy &&
        (c.preview != null || c.current != null || c.error != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !leaving) {
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 150),
          );
        }
      });
    }
  }

  void _exit() {
    if (leaving || c.busy || c.uncertain) return;
    setState(() => leaving = true);
    FocusScope.of(context).unfocus();
    widget.onExit(c.outcome, c.current ?? c.payment);
  }

  Widget _heading(String text) => Semantics(
    header: true,
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _notice(String text) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(text),
    ),
  );

  Widget _summary(PaymentJson input) =>
      c.payment!.fuel ? FuelSummary(input) : ExpenseSummary(input);

  Widget _form(PaymentSnapshot payment) {
    final data = PaymentFormData(
      input: c.values ?? payment.input,
      purchase: widget.purchase,
      busy: c.busy,
      error: c.error,
      dateError: c.error == 'invalid_date'
          ? 'Alış günü ile bugün arasında bir tarih girin.'
          : null,
      check: c.check,
      edit: c.revise,
      cancel: _exit,
    );
    return payment.fuel ? RefuelingForm.change(data) : ExpenseForm.change(data);
  }

  List<Widget> _comparison(
    PaymentSnapshot payment,
    PaymentSnapshot current,
  ) => [
    _notice('Bu kayıt başka bir cihazda değiştirildi.'),
    _heading(
      widget.deleting
          ? 'Silmek istediğiniz eski kayıt'
          : 'Sizin değişikliğiniz',
    ),
    _summary(c.values ?? payment.input),
    const Divider(),
    _heading('Güncel kayıt'),
    _summary(current.input),
    const SizedBox(height: 16),
    FilledButton(onPressed: _exit, child: const Text('Güncel kaydı kullan')),
    if (widget.deleting)
      OutlinedButton(
        onPressed: c.acceptCurrent,
        child: const Text('Güncel kayıt için silmeyi incele'),
      )
    else
      OutlinedButton(
        onPressed: c.recheckMine,
        child: const Text('Değişikliğimi yeniden kontrol et'),
      ),
  ];

  List<Widget> _review(ChangePreview preview) {
    final input = c.values!;
    final total = preview.calculatedCents;
    final paid = BigInt.from(input['amountCents'] as int);
    final previous = preview.previous;
    return [
      _heading('Yeni bilgiler'),
      _summary(input),
      if (total != null && total != paid)
        _notice(
          'Hesaplanan ${money(total)}. Ödenen ${money(paid)}. '
          'Aradaki fark ${money((total - paid).abs())}. Ödediğiniz tutar kaydedilecek.',
        ),
      if (previous != null) ...[
        const Divider(),
        _heading('Benzer ödeme'),
        _summary(previous.input),
        _notice(
          'Bu iki ödeme ayrıysa onaylayın. Yalnızca düzenlediğiniz kayıt değişecek.',
        ),
      ],
      if (!c.uncertain) ...[
        const SizedBox(height: 16),
        FilledButton(
          onPressed: c.busy
              ? null
              : () => c.confirmEdit(separate: previous != null),
          child: Text(
            previous == null
                ? 'Değişiklikleri kaydet'
                : 'Ayrı ödeme olarak onayla',
          ),
        ),
        OutlinedButton(
          onPressed: c.busy ? null : c.revise,
          child: const Text('Bilgileri düzelt'),
        ),
      ],
    ];
  }

  List<Widget> _deletion(PaymentSnapshot payment) => [
    _heading(payment.fuel ? 'Yakıt dolumu' : 'Gider'),
    _summary(payment.input),
    _notice(
      'Bu ödeme ve ayrıntıları kalıcı olarak silinecek. Bu işlem geri alınamaz.',
    ),
    if (!c.uncertain)
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.error,
          foregroundColor: Theme.of(context).colorScheme.onError,
        ),
        onPressed: c.busy
            ? null
            : () => c.confirmDelete(reviewedVersion: payment.version),
        child: const Text('Ödemeyi kalıcı olarak sil'),
      ),
  ];

  String _message(String code) => switch (code) {
    'invalid_odometer' => 'Kilometre alıştan ve önceki sayaçtan düşük, sonraki sayaçtan yüksek olamaz.',
    'invalid_date' => 'Tarihi kontrol edin.',
    'rate_limit' => 'Çok sık denediniz. Biraz bekleyip yeniden deneyin.',
    'request_conflict' =>
      'Bu istek başka bir işlemde kullanılmış. Kaydı yeniden kontrol edin.',
    'network' => 'Bağlantı kurulamadı. Bilgilerinizi yeniden kontrol edin.',
    _ => 'İşlem tamamlanamadı. Bilgileri kontrol edip yeniden deneyin.',
  };

  @override
  Widget build(BuildContext context) {
    final payment = c.payment;
    if (payment == null || leaving) return const SizedBox.shrink();
    final comparing = c.current != null;
    final reviewing = widget.deleting || c.preview != null;
    final title = comparing
        ? 'Kayıtları karşılaştır'
        : widget.deleting
        ? 'Ödemeyi sil'
        : c.preview != null
        ? 'Bilgileri kontrol et'
        : payment.fuel
        ? 'Dolumu düzenle'
        : 'Gideri düzenle';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              '${widget.name} • $title',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 16),
          if (c.busy) _notice('İşlem sürüyor…'),
          if (c.uncertain)
            _notice('İşlem sonucu alınamadı. Aynı isteği yeniden deneyin.')
          else if (c.error != null)
            _notice(_message(c.error!)),
          if (c.current case final current?)
            ..._comparison(payment, current)
          else if (widget.deleting)
            ..._deletion(payment)
          else if (c.preview case final preview?)
            ..._review(preview)
          else
            _form(payment),
          if (c.uncertain)
            FilledButton(
              onPressed: c.retry,
              child: const Text('Aynı isteği yeniden dene'),
            )
          else if (reviewing && !comparing)
            TextButton(
              onPressed: c.busy ? null : _exit,
              child: const Text('Vazgeç'),
            ),
        ],
      ),
    );
  }
}
