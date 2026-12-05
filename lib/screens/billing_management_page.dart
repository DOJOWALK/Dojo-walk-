import 'package:flutter/material.dart';
import '../services/auth_service.dart';

const _orange = Color(0xFFF47B20);
const _slate = Color(0xFF475569);

class BillingManagementPage extends StatefulWidget {
  const BillingManagementPage({super.key});

  @override
  State<BillingManagementPage> createState() => _BillingManagementPageState();
}

class _BillingManagementPageState extends State<BillingManagementPage>
    with SingleTickerProviderStateMixin {
  final _api = AuthService.instance;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _versions = [];
  List<Map<String, dynamic>> _bills = [];
  List<Map<String, dynamic>> _discounts = [];
  List<Map<String, dynamic>> _coupons = [];
  List<Map<String, dynamic>> _holidays = [];

  bool get _hi => Localizations.localeOf(context).languageCode == 'hi';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        _api.getAuthenticatedJson('/v1/billing/summary'),
        _api.getAuthenticatedJson('/v1/pricing'),
        _api.getAuthenticatedJson('/v1/billing/bills'),
        _api.getAuthenticatedJson('/v1/billing/discounts'),
        _api.getAuthenticatedJson('/v1/billing/coupons'),
        _api.getAuthenticatedJson('/v1/billing/holidays'),
      ]);
      if (!mounted) return;
      setState(() {
        _summary = Map<String, dynamic>.from(results[0]['summary'] as Map? ?? {});
        _versions = _maps(results[1]['versions']);
        _bills = _maps(results[2]['bills']);
        _discounts = _maps(results[3]['discounts']);
        _coupons = _maps(results[4]['coupons']);
        _holidays = _maps(results[5]['holidays']);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _loading = false; _error = error.toString().replaceFirst('Exception: ', ''); });
    }
  }

  List<Map<String, dynamic>> _maps(dynamic value) {
    if (value is! List) return [];
    return value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
  }

  String _money(dynamic value) => '₹${(value is num ? value.toInt() : 0)}';
  String _date(dynamic value) {
    if (value is! String || value.isEmpty) return '—';
    return value.length >= 10 ? value.substring(0, 10) : value;
  }

  List<Map<String, dynamic>> _defaultPlans(String scope) {
    if (scope == 'monthly') {
      return [
        {'id':'monthly_once','name':'Single Walk','walksPerDay':1,'walkDurationMinutes':30,'price':1999,'active':true},
        {'id':'monthly_both','name':'Double Walk','walksPerDay':2,'walkDurationMinutes':30,'price':2999,'active':true},
        {'id':'monthly_triple','name':'Triple Walk','walksPerDay':3,'walkDurationMinutes':30,'price':3999,'active':true},
        {'id':'monthly_quad','name':'Quad Walk','walksPerDay':4,'walkDurationMinutes':30,'price':4999,'active':true},
      ];
    }
    return [
      {'id':'temporary_single','name':'Single Walk','walksPerDay':1,'walkDurationMinutes':30,'price':99,'active':true},
      {'id':'temporary_double','name':'Double Walk','walksPerDay':2,'walkDurationMinutes':30,'price':180,'active':true},
      {'id':'temporary_triple','name':'Triple Walk','walksPerDay':3,'walkDurationMinutes':30,'price':270,'active':true},
      {'id':'temporary_quad','name':'Quad Walk','walksPerDay':4,'walkDurationMinutes':30,'price':360,'active':true},
    ];
  }

  Map<String, dynamic>? _latestVersion(String scope) {
    final rows = _versions.where((item) =>
      item['pricing_scope'] == scope || item['pricingScope'] == scope).toList();
    rows.sort((a,b) => (b['version_number'] as num? ?? 0).compareTo(a['version_number'] as num? ?? 0));
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> _editPlanPrices(String scope) async {
    final latest = _latestVersion(scope);
    final rawPayload = latest?['payload'];
    final plans = rawPayload is Map && rawPayload['plans'] is List
        ? _maps(rawPayload['plans'])
        : _defaultPlans(scope);
    if (plans.isEmpty) return;
    String selectedId = plans.first['id'].toString();
    final initialPlan = plans.first;
    final price = TextEditingController(text: '${initialPlan['price']}');
    final effective = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    String applyTo = 'new_only';
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (context, setDialog) {
        return AlertDialog(
          title: Text(_hi ? 'Plan Price Update' : 'Update plan price'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: selectedId,
              decoration: InputDecoration(labelText: _hi ? 'Plan' : 'Plan'),
              items: plans.map((item) => DropdownMenuItem(
                value: item['id'].toString(),
                child: Text(item['name']?.toString() ?? item['id'].toString()),
              )).toList(),
              onChanged: (value) {
                if (value == null) return;
                setDialog(() { selectedId = value; price.text = '${plans.firstWhere((item) => item['id'].toString() == value)['price']}'; });
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: _hi ? 'नई कीमत (₹)' : 'New price (₹)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: effective,
              decoration: InputDecoration(labelText: _hi ? 'Effective Date (YYYY-MM-DD)' : 'Effective date (YYYY-MM-DD)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: applyTo,
              decoration: InputDecoration(labelText: _hi ? 'किस पर लागू होगा' : 'Apply to'),
              items: [
                DropdownMenuItem(value:'new_only',child:Text(_hi?'नए ग्राहक':'New customers only')),
                DropdownMenuItem(value:'next_renewal',child:Text(_hi?'अगले Renewal पर':'Existing customers at next renewal')),
              ],
              onChanged: (value) { if(value!=null)setDialog(()=>applyTo=value); },
            ),
            const SizedBox(height: 8),
            Text(_hi
              ? 'पुरानी Paid Booking और Generated Bill की कीमत नहीं बदलेगी।'
              : 'Paid bookings and generated historical bills will not change.',
              style: Theme.of(context).textTheme.bodySmall),
          ])),
          actions: [
            TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
            FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Preview':'Preview')),
          ],
        );
      }),
    );
    if (result != true || !mounted) return;
    final newPrice = int.tryParse(price.text.trim());
    final date = DateTime.tryParse(effective.text.trim());
    if (newPrice == null || newPrice < 0 || date == null) {
      _message(_hi ? 'कीमत या तारीख सही नहीं है।' : 'Enter a valid price and effective date.');
      return;
    }
    final oldPrice = (plans.firstWhere((item)=>item['id'].toString()==selectedId)['price'] as num).toInt();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_hi?'Publish से पहले पुष्टि':'Confirm pricing publish'),
        content: Text('${plans.firstWhere((item)=>item['id'].toString()==selectedId)['name']}\nOld: ${_money(oldPrice)}  →  New: ${_money(newPrice)}\nEffective: ${effective.text}\nScope: $applyTo'),
        actions: [
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'वापस':'Back')),
          FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Confirm':'Confirm')),
        ],
      ),
    );
    if(confirmed!=true)return;
    final updatedPlans=plans.map((item)=>{
      ...item,
      if(item['id'].toString()==selectedId)'price':newPrice,
    }).toList();
    final scopeVersions=_versions.where((item)=>item['pricing_scope']==scope||item['pricingScope']==scope);
    final nextVersion=scopeVersions.fold<int>(0,(max,item){
      final value=item['version_number']??item['versionNumber']??0;
      return value is num && value.toInt()>max?value.toInt():max;
    })+1;
    await _save(() async {
      final draft=await _api.postAuthenticatedJson('/v1/pricing/drafts',{
        'pricingScope':scope,
        'versionNumber':nextVersion,
        'effectiveAt':'${effective.text.trim()}T00:00:00+05:30',
        'appliesTo':{'customers':applyTo},
        'payload':{'plans':updatedPlans},
      });
      await _api.postAuthenticatedJson('/v1/pricing/${draft['id']}/publish',{
        'effectiveAt':'${effective.text.trim()}T00:00:00+05:30',
        'reason':'Admin pricing update',
      });
    });
  }

  Future<void> _editStandardRate() async {
    final latest=_latestVersion('standard_rate');
    final payload=latest?['payload'];
    final rate=TextEditingController(text:'${payload is Map ? payload['perWalkRate']??100 : 100}');
    final duration=TextEditingController(text:'${payload is Map ? payload['walkDurationMinutes']??30 : 30}');
    final effective=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>AlertDialog(
      title:Text(_hi?'Standard Per-Walk Rate':'Standard Per-Walk Rate'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:rate,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'प्रति वॉक दर ₹':'Rate per walk ₹')),
        TextField(controller:duration,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'Walk Duration मिनट':'Walk duration minutes')),
        TextField(controller:effective,decoration:const InputDecoration(labelText:'Effective date YYYY-MM-DD')),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Preview':'Preview')),
      ],
    ));
    if(confirmed!=true)return;
    final amount=int.tryParse(rate.text.trim()),minutes=int.tryParse(duration.text.trim()),date=DateTime.tryParse(effective.text.trim());
    if(amount==null||amount<0||minutes==null||minutes<=0||date==null){_message(_hi?'दर, अवधि या तारीख सही नहीं है।':'Enter a valid rate, duration and date.');return;}
    final next=(_versions.where((v)=>v['pricing_scope']=='standard_rate').fold<int>(0,(m,v){final n=v['version_number'];return n is num&&n.toInt()>m?n.toInt():m;}))+1;
    final oldRate=payload is Map?(payload['perWalkRate']??100):100;
    final okay=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(_hi?'Confirm Update':'Confirm update'),
      content:Text('Old: ${_money(oldRate)} • New: ${_money(amount)}\nDuration: $minutes min\nEffective: ${effective.text}'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(_hi?'वापस':'Back')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(_hi?'Publish':'Publish'))],
    ));
    if(okay!=true)return;
    await _save(()async{
      final draft=await _api.postAuthenticatedJson('/v1/pricing/drafts',{
        'pricingScope':'standard_rate','versionNumber':next,
        'effectiveAt':'${effective.text.trim()}T00:00:00+05:30',
        'appliesTo':{'customers':'new_only'},
        'payload':{'perWalkRate':amount,'walkDurationMinutes':minutes},
      });
      await _api.postAuthenticatedJson('/v1/pricing/${draft['id']}/publish',{'effectiveAt':'${effective.text.trim()}T00:00:00+05:30','reason':'Standard per-walk rate update'});
    });
  }

  Future<void> _editSundayAddon() async {
    final latest=_latestVersion('sunday_addon');
    final payload=latest?['payload'];
    String method=payload is Map&&payload['pricingMethod']=='fixed_monthly'?'fixed_monthly':'per_sunday';
    final initial=payload is Map?(payload[method=='per_sunday'?'perSundayPrice':'fixedMonthlyPrice']??0):0;
    final price=TextEditingController(text:'$initial');
    final effective=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:Text(_hi?'Sunday Add-on Price':'Sunday Add-on price'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        DropdownButtonFormField<String>(
          value:method,
          items:const[
            DropdownMenuItem(value:'per_sunday',child:Text('Per Sunday')),
            DropdownMenuItem(value:'fixed_monthly',child:Text('Fixed monthly')),
          ],
          onChanged:(value){if(value!=null)setDialog(()=>method=value);},
        ),
        TextField(controller:price,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:method=='per_sunday'?'Price per Sunday ₹':'Monthly add-on ₹')),
        TextField(controller:effective,decoration:const InputDecoration(labelText:'Effective date YYYY-MM-DD')),
        const SizedBox(height:8),
        Text(_hi?'यह केवल opt-in Monthly Plans पर लागू होगा।':'This applies only to opted-in monthly plans.',style:Theme.of(ctx).textTheme.bodySmall),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Save':'Save')),
      ],
    )));
    if(confirmed!=true)return;
    final amount=int.tryParse(price.text.trim()),date=DateTime.tryParse(effective.text.trim());
    if(amount==null||amount<0||date==null){_message(_hi?'Add-on राशि या तारीख सही नहीं है।':'Enter a valid add-on amount and date.');return;}
    final next=(_versions.where((v)=>v['pricing_scope']=='sunday_addon').fold<int>(0,(m,v){final n=v['version_number'];return n is num&&n.toInt()>m?n.toInt():m;}))+1;
    await _save(()async{
      final draft=await _api.postAuthenticatedJson('/v1/pricing/drafts',{
        'pricingScope':'sunday_addon','versionNumber':next,
        'effectiveAt':'${effective.text.trim()}T00:00:00+05:30',
        'appliesTo':{'customers':'new_only'},
        'payload':{
          'enabled':true,'pricingMethod':method,
          if(method=='per_sunday')'perSundayPrice':amount,
          if(method=='fixed_monthly')'fixedMonthlyPrice':amount,
          'eligiblePlans':['monthly_once','monthly_both','monthly_triple','monthly_quad'],
        },
      });
      await _api.postAuthenticatedJson('/v1/pricing/${draft['id']}/publish',{'effectiveAt':'${effective.text.trim()}T00:00:00+05:30','reason':'Sunday Add-on pricing update'});
    });
  }

  Future<void> _showInvoice(Map<String,dynamic> bill) async {
    try {
      final result=await _api.getAuthenticatedJson('/v1/billing/invoices/${Uri.encodeComponent(bill['id'].toString())}');
      if(!mounted)return;
      final invoice=Map<String,dynamic>.from(result['invoice'] as Map);
      await showDialog<void>(context:context,builder:(dialogContext)=>AlertDialog(
        title:Text(invoice['invoiceNumber']?.toString()??'Invoice'),
        content:SingleChildScrollView(child:Column(
          crossAxisAlignment:CrossAxisAlignment.start,
          mainAxisSize:MainAxisSize.min,
          children:[
            Text('Billing: ${invoice['billingStatus']} • Payment: ${invoice['paymentStatus']}'),
            Text('Period: ${_date(invoice['billingPeriodStart'])} – ${_date(invoice['billingPeriodEnd'])}'),
            const Divider(),
            _invoiceRow('Plan',_money(invoice['originalAmount'])),
            _invoiceRow('Sunday Add-on',_money(invoice['sundayAddonAmount'])),
            _invoiceRow('Discount','-${_money(invoice['discountAmount'])}'),
            _invoiceRow('Final Bill',_money(invoice['finalAmount'])),
            _invoiceRow('Received',_money(invoice['receivedAmount'])),
            _invoiceRow('Refunded',_money(invoice['refundedAmount'])),
            _invoiceRow('Outstanding',_money(invoice['outstandingAmount'])),
            const Divider(),
            Text(_hi?'Payment History':'Payment history',style:const TextStyle(fontWeight:FontWeight.bold)),
            for(final payment in _maps(invoice['payments']))
              Text('${_date(payment['paidAt'])} • ${payment['method']} • ${_money(payment['amount'])}'),
            if(_maps(invoice['adjustments']).isNotEmpty) ...[
              const Divider(),
              Text(_hi?'Adjustments':'Adjustments',style:const TextStyle(fontWeight:FontWeight.bold)),
              for(final adjustment in _maps(invoice['adjustments']))
                Text('${adjustment['type']} • ${_money(adjustment['amount'])} • ${adjustment['reason']}'),
            ],
          ],
        )),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext),child:Text(_hi?'बंद करें':'Close')),
        ],
      ));
    }catch(error){
      _message(error.toString().replaceFirst('Exception: ',''));
    }
  }

  Widget _invoiceRow(String title,String value)=>Padding(
    padding:const EdgeInsets.symmetric(vertical:3),
    child:Row(children:[Expanded(child:Text(title)),Text(value,style:const TextStyle(fontWeight:FontWeight.w600))]),
  );

  Future<void> _recordPayment(Map<String,dynamic> bill) async {
    final amount=TextEditingController();
    final cash=TextEditingController();
    final upi=TextEditingController();
    String method='cash';
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(context,setDialog)=>AlertDialog(
        title:Text(_hi?'Payment दर्ज करें':'Record payment'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          Text('Outstanding: ${_money(bill['outstandingAmount'])}'),
          TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'प्राप्त राशि':'Amount received')),
          DropdownButtonFormField<String>(
            value:method,
            items:const [
              DropdownMenuItem(value:'cash',child:Text('Cash')),
              DropdownMenuItem(value:'upi',child:Text('UPI')),
              DropdownMenuItem(value:'cash_upi',child:Text('Cash + UPI')),
              DropdownMenuItem(value:'other',child:Text('Other')),
            ],
            onChanged:(value){if(value!=null)setDialog(()=>method=value);},
          ),
          if(method=='cash_upi')...[
            TextField(controller:cash,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Cash amount')),
            TextField(controller:upi,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'UPI amount')),
          ],
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Save':'Save')),
        ],
      ),
    ));
    if(confirmed!=true)return;
    final received=int.tryParse(amount.text.trim());
    final cashAmount=int.tryParse(cash.text.trim())??0;
    final upiAmount=int.tryParse(upi.text.trim())??0;
    if(received==null||received<=0||(method=='cash_upi'&&cashAmount+upiAmount!=received)){
      _message(_hi?'Payment राशि या Cash/UPI विभाजन सही नहीं है।':'Enter a valid amount and matching Cash/UPI split.');
      return;
    }
    await _save(() async {
      await _api.postAuthenticatedJson('/v1/billing/payments',{
        'billId':bill['id'],
        'amount':received,
        'paymentMethod':method,
        'cashAmount':method=='cash'?received:cashAmount,
        'upiAmount':method=='upi'?received:upiAmount,
        'idempotencyKey':'payment-${bill['id']}-${DateTime.now().microsecondsSinceEpoch}',
        'paidAt':DateTime.now().toIso8601String(),
      });
    });
  }

  Future<void> _createDiscount() async {
    final value=TextEditingController(text:'10');
    final max=TextEditingController();
    final id='discount-${DateTime.now().microsecondsSinceEpoch}';
    String type='percentage';
    String scope='temporary';
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(context,setDialog)=>AlertDialog(
        title:Text(_hi?'Discount Rate जोड़ें':'Add discount rate'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          DropdownButtonFormField<String>(value:scope,items:const[
            DropdownMenuItem(value:'monthly',child:Text('Monthly')),
            DropdownMenuItem(value:'temporary',child:Text('Temporary')),
          ],onChanged:(v){if(v!=null)setDialog(()=>scope=v);}),
          DropdownButtonFormField<String>(value:type,items:const[
            DropdownMenuItem(value:'percentage',child:Text('Percentage')),
            DropdownMenuItem(value:'fixed',child:Text('Fixed amount')),
          ],onChanged:(v){if(v!=null)setDialog(()=>type=v);}),
          TextField(controller:value,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:type=='percentage'?'Discount % (basis points not used here)':'Discount amount ₹')),
          TextField(controller:max,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Maximum discount ₹ (optional)')),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Save':'Save')),
        ],
      ),
    ));
    if(confirmed!=true)return;
    final entered=int.tryParse(value.text.trim());
    final maximum=max.text.trim().isEmpty?null:int.tryParse(max.text.trim());
    if(entered==null||entered<=0||(type=='percentage'&&entered>100)||(max.text.trim().isNotEmpty&&(maximum==null||maximum<0))){
      _message(_hi?'Discount value सही नहीं है।':'Invalid discount value.');
      return;
    }
    await _save(() async {
      await _api.postAuthenticatedJson('/v1/billing/discounts',{
        'id':id,'status':'active',
        'effectiveAt':DateTime.now().toIso8601String(),
        'config':{
          'discountType':type,
          'discountValue':type=='percentage'?entered*100:entered,
          'maximumDiscount':maximum,
          'bookingTypes':[scope],
        },
      });
    });
  }

  Future<void> _createCoupon() async {
    final code=TextEditingController();
    final value=TextEditingController(text:'10');
    String type='percentage';
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(context,setDialog)=>AlertDialog(
        title:Text(_hi?'Coupon जोड़ें':'Add coupon'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:code,decoration:const InputDecoration(labelText:'Coupon code')),
          DropdownButtonFormField<String>(value:type,items:const[
            DropdownMenuItem(value:'percentage',child:Text('Percentage')),
            DropdownMenuItem(value:'fixed',child:Text('Fixed amount')),
          ],onChanged:(v){if(v!=null)setDialog(()=>type=v);}),
          TextField(controller:value,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Discount value')),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Save':'Save')),
        ],
      ),
    ));
    if(confirmed!=true)return;
    final discount=int.tryParse(value.text.trim());
    if(code.text.trim().isEmpty||discount==null||discount<=0||(type=='percentage'&&discount>100)){
      _message(_hi?'Coupon विवरण सही नहीं है।':'Enter valid coupon details.');
      return;
    }
    await _save(() async {
      await _api.postAuthenticatedJson('/v1/billing/coupons',{
        'id':'coupon-${DateTime.now().microsecondsSinceEpoch}',
        'code':code.text.trim(),
        'discountType':type,
        'discountValue':type=='percentage'?discount*100:discount,
        'startsAt':DateTime.now().toIso8601String(),
        'status':'active',
        'eligibility':{'bookingTypes':['monthly','temporary']},
      });
    });
  }

  Future<void> _createHoliday() async {
    final date=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    final name=TextEditingController();
    final reason=TextEditingController();
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>AlertDialog(
      title:Text(_hi?'Holiday जोड़ें':'Add holiday'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        TextField(controller:name,decoration:InputDecoration(labelText:_hi?'Holiday नाम':'Holiday name')),
        TextField(controller:date,decoration:const InputDecoration(labelText:'Date YYYY-MM-DD')),
        TextField(controller:reason,decoration:InputDecoration(labelText:_hi?'कारण (वैकल्पिक)':'Reason (optional)')),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Save':'Save')),
      ],
    ));
    if(confirmed!=true)return;
    await _save(() async {
      await _api.postAuthenticatedJson('/v1/billing/holidays',{
        'date':date.text.trim(),'name':name.text.trim(),'reason':reason.text.trim(),
        'holidayType':'additional','applicableBookingTypes':['temporary'],'isServiceDay':false,
      });
    });
  }

  Future<void> _save(Future<void> Function() action) async {
    if(mounted)setState(()=>_saving=true);
    try{
      await action();
      await _load();
      if(mounted)_message(_hi?'Cloud पर सफलतापूर्वक सेव हुआ।':'Saved successfully to Cloud.');
    }catch(error){
      if(mounted)_message(error.toString().replaceFirst('Exception: ',''));
    }finally{
      if(mounted)setState(()=>_saving=false);
    }
  }

  void _message(String message){
    if(!mounted)return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));
  }

  Widget _metric(String title,dynamic value,{String? subtitle}){
    return Card(child:Padding(
      padding:const EdgeInsets.all(14),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(title,style:Theme.of(context).textTheme.bodySmall),
        const SizedBox(height:6),
        Text(_money(value),style:const TextStyle(fontSize:20,fontWeight:FontWeight.w800,color:_slate)),
        if(subtitle!=null)Text(subtitle,style:Theme.of(context).textTheme.bodySmall),
      ]),
    ));
  }

  Widget _overview(){
    return RefreshIndicator(
      onRefresh:_load,
      child:ListView(padding:const EdgeInsets.all(16),children:[
        GridView.count(
          crossAxisCount:2,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),
          childAspectRatio:1.75,crossAxisSpacing:10,mainAxisSpacing:4,
          children:[
            _metric(_hi?'Total Bills':'Total billed',_summary['billedAmount']),
            _metric(_hi?'प्राप्त राशि':'Received',_summary['receivedAmount']),
            _metric(_hi?'बकाया':'Outstanding',_summary['outstandingAmount']),
            _metric(_hi?'Overdue':'Overdue',_summary['overdueAmount']),
          ],
        ),
        Card(child:ListTile(
          leading:const Icon(Icons.receipt_long,color:_orange),
          title:Text(_hi?'कुल Bills':'Bills'),
          trailing:Text('${_summary['billCount']??0}',style:const TextStyle(fontWeight:FontWeight.bold)),
        )),
        Card(child:ListTile(
          leading:const Icon(Icons.payments_outlined,color:_orange),
          title:const Text('Cash / UPI'),
          subtitle:Text('Cash ${_money(_summary['cashReceived'])}  •  UPI ${_money(_summary['upiReceived'])}'),
        )),
        const SizedBox(height:12),
        FilledButton.icon(onPressed:_load,icon:const Icon(Icons.refresh),label:Text(_hi?'Refresh':'Refresh')),
      ]),
    );
  }

  Widget _pricing(){
    return ListView(padding:const EdgeInsets.all(16),children:[
      Row(children:[
        Expanded(child:Text(_hi?'Published Pricing Versions':'Pricing versions',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold))),
        IconButton(onPressed:_load,icon:const Icon(Icons.refresh)),
      ]),
      Wrap(spacing:8,runSpacing:8,children:[
        FilledButton.icon(onPressed:_saving?null:()=>_editPlanPrices('monthly'),icon:const Icon(Icons.calendar_month),label:Text(_hi?'Monthly Price':'Monthly plans')),
        FilledButton.icon(onPressed:_saving?null:()=>_editPlanPrices('temporary'),icon:const Icon(Icons.today),label:Text(_hi?'Temporary Price':'Temporary plans')),
        FilledButton.icon(onPressed:_saving?null:_editStandardRate,icon:const Icon(Icons.payments_outlined),label:Text(_hi?'Per-Walk Rate':'Standard rate')),
        FilledButton.icon(onPressed:_saving?null:_editSundayAddon,icon:const Icon(Icons.wb_sunny_outlined),label:Text(_hi?'Sunday Add-on':'Sunday Add-on')),
      ]),
      const SizedBox(height:12),
      for(final version in _versions)
        Card(child:ListTile(
          title:Text('${version['pricing_scope']??version['pricingScope']} • v${version['version_number']??version['versionNumber']}'),
          subtitle:Text('${version['status']} • ${_date(version['effective_at']??version['effectiveAt'])}'),
          trailing:const Icon(Icons.verified_outlined,color:_orange),
        )),
      if(_versions.isEmpty)Padding(padding:const EdgeInsets.all(16),child:Text(_hi?'अभी कोई Pricing Version प्रकाशित नहीं है।':'No pricing versions have been published yet.')),
    ]);
  }

  Widget _bills(){
    return RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(16),children:[
      Row(children:[
        Expanded(child:Text(_hi?'Billing History':'Billing history',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold))),
        Text('${_bills.length}'),
      ]),
      for(final bill in _bills)
        Card(child:ListTile(
          title:Text('${bill['invoiceNumber']} • ${_money(bill['finalAmount'])}'),
          subtitle:Text('${bill['billingStatus']} / ${bill['paymentStatus']}\nDue: ${_money(bill['outstandingAmount'])} • ${_date(bill['invoiceDate'])}'),
          isThreeLine:true,
          onTap:()=>_showInvoice(bill),
          trailing:PopupMenuButton<String>(
            onSelected:(value){if(value=='invoice')_showInvoice(bill);if(value=='payment')_recordPayment(bill);},
            itemBuilder:(_)=>[
              PopupMenuItem(value:'invoice',child:Text(_hi?'Invoice देखें':'View invoice')),
              PopupMenuItem(value:'payment',child:Text(_hi?'Payment जोड़ें':'Record payment')),
            ],
          ),
        )),
      if(_bills.isEmpty)Padding(padding:const EdgeInsets.all(16),child:Text(_hi?'अभी कोई Bill नहीं है।':'No bills found.')),
    ]));
  }

  Widget _rules(){
    return ListView(padding:const EdgeInsets.all(16),children:[
      FilledButton.icon(onPressed:_saving?null:_createDiscount,icon:const Icon(Icons.percent),label:Text(_hi?'Discount Rate जोड़ें':'Add discount rate')),
      for(final item in _discounts)
        Card(child:ListTile(
          title:Text('${item['config']?['discountType']} • ${item['config']?['discountValue']}'),
          subtitle:Text('${item['status']} • ${_date(item['effectiveAt'])}'),
        )),
      const Divider(height:28),
      FilledButton.icon(onPressed:_saving?null:_createCoupon,icon:const Icon(Icons.local_offer_outlined),label:Text(_hi?'Coupon जोड़ें':'Add coupon')),
      for(final item in _coupons)
        Card(child:ListTile(title:Text(item['code'].toString()),subtitle:Text('${item['discountType']} • ${item['discountValue']} • ${item['status']}'))),
      const Divider(height:28),
      FilledButton.icon(onPressed:_saving?null:_createHoliday,icon:const Icon(Icons.event_busy_outlined),label:Text(_hi?'Temporary Holiday जोड़ें':'Add temporary holiday')),
      for(final item in _holidays)
        Card(child:ListTile(title:Text('${item['name']}'),subtitle:Text('${_date(item['date'])} • ${item['holidayType']} • ${item['active']==true?'Active':'Inactive'}'))),
    ]);
  }

  @override
  Widget build(BuildContext context){
    return DefaultTabController(
      length:4,
      child:Scaffold(
        appBar:AppBar(
          title:Text(_hi?'Billing & Pricing':'Billing & Pricing'),
          bottom:TabBar(isScrollable:true,tabs:[
            Tab(text:_hi?'Overview':'Overview'),
            Tab(text:_hi?'Plans':'Plans'),
            Tab(text:_hi?'Bills':'Bills'),
            Tab(text:_hi?'Rules':'Rules'),
          ]),
          actions:[IconButton(onPressed:_loading?null:_load,icon:const Icon(Icons.refresh))],
        ),
        body:_loading
          ? const Center(child:CircularProgressIndicator(color:_orange))
          : _error!=null
            ? Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(
                mainAxisSize:MainAxisSize.min,children:[
                  const Icon(Icons.cloud_off_outlined,size:42,color:_orange),
                  const SizedBox(height:12),
                  Text(_error!,textAlign:TextAlign.center),
                  const SizedBox(height:12),
                  FilledButton(onPressed:_load,child:Text(_hi?'Retry':'Retry')),
                ],
              )))
            : Stack(children:[
                TabBarView(children:[_overview(),_pricing(),_bills(),_rules()]),
                if(_saving)const Align(alignment:Alignment.topCenter,child:LinearProgressIndicator(color:_orange)),
              ]),
      ),
    );
  }
}
