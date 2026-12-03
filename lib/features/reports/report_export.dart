import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/format.dart';
import '../../domain/analytics/store_analytics.dart';
import '../../domain/calculator/profit_calculator.dart';
import '../../domain/models/product.dart';

/// نصوص التقرير بعد الترجمة (تُمرر من الواجهة).
class ReportLabels {
  const ReportLabels(this.t, {required this.isAr});
  final String Function(String key) t;
  final bool isAr;
}

class ReportExporter {
  const ReportExporter._();

  static String _m(double v, bool ar) => Fmt.money(v, ar: ar, isolate: false);
  static String _p(double? v) => Fmt.percent(v, isolate: false);

  static List<List<String>> _summaryRows(PeriodComparison c, ReportLabels l) {
    final cur = c.current, prev = c.previous;
    String ch(double? x) => Fmt.signedPercent(x);
    return [
      [l.t('metric'), l.t('current_period'), l.t('previous_period'), l.t('change')],
      [l.t('total_sales'), _m(cur.revenue, l.isAr), _m(prev.revenue, l.isAr), ch(c.revenueChange)],
      [l.t('product_costs'), _m(cur.productCosts, l.isAr), _m(prev.productCosts, l.isAr), ch(PeriodComparison.change(cur.productCosts, prev.productCosts))],
      [l.t('expenses'), _m(cur.expenses, l.isAr), _m(prev.expenses, l.isAr), ch(PeriodComparison.change(cur.expenses, prev.expenses))],
      [l.t('net_profit'), _m(cur.netProfit, l.isAr), _m(prev.netProfit, l.isAr), ch(c.profitChange)],
      [l.t('profit_margin'), _p(cur.margin), _p(prev.margin), ''],
      [l.t('total_orders'), '${cur.orders}', '${prev.orders}', ch(c.ordersChange)],
      [l.t('vat_collected'), _m(cur.vatCollected, l.isAr), _m(prev.vatCollected, l.isAr), ''],
    ];
  }

  static Future<Uint8List> pdf({
    required String storeName,
    required String periodTitle,
    required PeriodComparison comparison,
    required List<Product> products,
    required ReportLabels labels,
  }) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/IBMPlexSansArabic-Bold.ttf'));
    final dir = labels.isAr ? pw.TextDirection.rtl : pw.TextDirection.ltr;
    final green = PdfColor.fromInt(0xFF0B4D33);
    final doc = pw.Document(title: '${labels.t('report')} - $storeName');
    final cur = comparison.current;

    pw.Widget table(List<List<String>> rows) => pw.TableHelper.fromTextArray(
          data: rows,
          headerStyle: pw.TextStyle(font: bold, color: PdfColors.white, fontSize: 10),
          headerDecoration: pw.BoxDecoration(color: green),
          cellStyle: pw.TextStyle(font: regular, fontSize: 9),
          cellAlignment: labels.isAr ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
          headerAlignment: labels.isAr ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        );

    final top = cur.topProducts.take(5).map((p) => [p.name, '${p.units}', _m(p.revenue, labels.isAr), _m(p.profit, labels.isAr)]).toList();
    final least = cur.leastProfitable.take(5).map((p) => [p.name, '${p.units}', _m(p.revenue, labels.isAr), _m(p.profit, labels.isAr)]).toList();
    final perfHeader = [labels.t('product'), labels.t('units'), labels.t('sales'), labels.t('profit')];

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: dir,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        margin: const pw.EdgeInsets.all(32),
        header: (_) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 10),
          decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: green, width: 2))),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('${labels.t('app_name')} · ${labels.t('report')}', style: pw.TextStyle(font: bold, fontSize: 16, color: green)),
                pw.Text(storeName, style: const pw.TextStyle(fontSize: 11)),
              ]),
              pw.Text(periodTitle, style: const pw.TextStyle(fontSize: 11)),
            ],
          ),
        ),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.center,
          child: pw.Text('${labels.t('slogan')} — ${ctx.pageNumber}/${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
        ),
        build: (_) => [
          pw.SizedBox(height: 12),
          pw.Text(labels.t('summary'), style: pw.TextStyle(font: bold, fontSize: 13)),
          pw.SizedBox(height: 6),
          table(_summaryRows(comparison, labels)),
          pw.SizedBox(height: 16),
          pw.Text(labels.t('best_products'), style: pw.TextStyle(font: bold, fontSize: 13)),
          pw.SizedBox(height: 6),
          table([perfHeader, ...(top.isEmpty ? [['—', '', '', '']] : top)]),
          pw.SizedBox(height: 16),
          pw.Text(labels.t('least_profitable'), style: pw.TextStyle(font: bold, fontSize: 13)),
          pw.SizedBox(height: 6),
          table([perfHeader, ...(least.isEmpty ? [['—', '', '', '']] : least)]),
          pw.SizedBox(height: 16),
          pw.Text(labels.t('expenses_by_category'), style: pw.TextStyle(font: bold, fontSize: 13)),
          pw.SizedBox(height: 6),
          table([
            [labels.t('category'), labels.t('amount')],
            ...cur.expensesByCategory.entries.map((e) => [labels.t('exp_${e.key.name}'), _m(e.value, labels.isAr)]),
            if (cur.expensesByCategory.isEmpty) ['—', ''],
          ]),
          pw.SizedBox(height: 16),
          pw.Text(labels.t('product_unit_economics'), style: pw.TextStyle(font: bold, fontSize: 13)),
          pw.SizedBox(height: 6),
          table([
            [labels.t('product'), labels.t('selling_price'), labels.t('total_cost'), labels.t('net_profit'), labels.t('profit_margin')],
            ...products.map((p) {
              final r = p.result;
              return [p.name, _m(p.input.sellingPrice, labels.isAr), _m(r.totalCost, labels.isAr), _m(r.netProfit, labels.isAr), _p(r.profitMargin)];
            }),
          ]),
        ],
      ),
    );
    return doc.save();
  }

  static Uint8List excel({
    required PeriodComparison comparison,
    required List<Product> products,
    required ReportLabels labels,
  }) {
    final x = Excel.createExcel();
    final defaultSheet = x.getDefaultSheet()!;

    void fill(String name, List<List<CellValue?>> rows) {
      final sh = x[name];
      sh.isRTL = labels.isAr;
      for (final r in rows) {
        sh.appendRow(r);
      }
    }

    TextCellValue t(String s) => TextCellValue(s);
    DoubleCellValue d(double v) => DoubleCellValue(roundMoney(v));

    final cur = comparison.current, prev = comparison.previous;
    fill(labels.t('summary'), [
      [t(labels.t('metric')), t(labels.t('current_period')), t(labels.t('previous_period'))],
      [t(labels.t('total_sales')), d(cur.revenue), d(prev.revenue)],
      [t(labels.t('product_costs')), d(cur.productCosts), d(prev.productCosts)],
      [t(labels.t('expenses')), d(cur.expenses), d(prev.expenses)],
      [t(labels.t('net_profit')), d(cur.netProfit), d(prev.netProfit)],
      [t(labels.t('profit_margin')), d((cur.margin ?? 0) * 100), d((prev.margin ?? 0) * 100)],
      [t(labels.t('total_orders')), IntCellValue(cur.orders), IntCellValue(prev.orders)],
      [t(labels.t('vat_collected')), d(cur.vatCollected), d(prev.vatCollected)],
    ]);
    fill(labels.t('product_performance'), [
      [t(labels.t('product')), t(labels.t('units')), t(labels.t('sales')), t(labels.t('profit'))],
      for (final p in cur.leastProfitable.reversed) [t(p.name), IntCellValue(p.units), d(p.revenue), d(p.profit)],
    ]);
    fill(labels.t('products'), [
      [
        t(labels.t('product')), t(labels.t('selling_price')), t(labels.t('product_cost')), t(labels.t('cost_shipping')),
        t(labels.t('cost_paymentGateway')), t(labels.t('cost_platformCommission')), t(labels.t('cost_ads')),
        t(labels.t('total_cost')), t(labels.t('net_profit')), t(labels.t('profit_margin')), t(labels.t('min_selling_price')),
      ],
      for (final p in products)
        () {
          final r = p.result;
          return <CellValue?>[
            t(p.name), d(p.input.sellingPrice), d(r.costs.productCost), d(r.costs.shipping),
            d(r.costs.paymentGateway), d(r.costs.platformCommission), d(r.costs.ads),
            d(r.totalCost), d(r.netProfit), d((r.profitMargin ?? 0) * 100),
            r.minimumSellingPrice == null ? null : d(r.minimumSellingPrice!),
          ];
        }(),
    ]);
    fill(labels.t('expenses'), [
      [t(labels.t('category')), t(labels.t('amount'))],
      for (final e in cur.expensesByCategory.entries) [t(labels.t('exp_${e.key.name}')), d(e.value)],
    ]);
    x.delete(defaultSheet);
    return Uint8List.fromList(x.encode()!);
  }
}
