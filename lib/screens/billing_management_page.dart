import 'package:flutter/material.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../data/app_data.dart';
import '../services/auth_service.dart';

const _orange = Color(0xFFF47B20);
const _slate = Color(0xFF475569);

class BillingManagementPage extends StatefulWidget {
  const BillingManagementPage({super.key, required this.data, this.initialTab = 0});
  final AppData data;
  final int initialTab;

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
  List<Map<String, dynamic>> _profiles = [];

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
        _api.getAuthenticatedJson('/v1/billing/profiles'),
      ]);
      if (!mounted) return;
      setState(() {
        _summary = Map<String, dynamic>.from(results[0]['summary'] as Map? ?? {});
        _versions = _maps(results[1]['versions']);
        _bills = _maps(results[2]['bills']);
        _discounts = _maps(results[3]['discounts']);
        _coupons = _maps(results[4]['coupons']);
        _holidays = _maps(results[5]['holidays']);
        _profiles = _maps(results[6]['profiles']);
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
  String _customerName(String id){
    for(final customer in widget.data.customers){if(customer.id==id)return customer.name;}
    return id;
  }
  String _discountLabel(dynamic type,dynamic value){
    final amount=value is num?value.toInt():0;
    if(type=='percentage')return '${(amount/100).toStringAsFixed(amount%100==0?0:2)}%';
    return _money(amount);
  }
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
    final now=DateTime.now();
    final rows = _versions.where((item) {
      final matches=item['pricing_scope']==scope||item['pricingScope']==scope;
      final status=item['status'];
      final effective=DateTime.tryParse((item['effective_at']??item['effectiveAt']??'').toString());
      return matches&&(status=='published'||status=='scheduled')&&effective!=null&&!effective.isAfter(now);
    }).toList();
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
    final planName = TextEditingController(text:initialPlan['name']?.toString()??'');
    final walksPerDay = TextEditingController(text:'${initialPlan['walksPerDay']??1}');
    final walkDuration = TextEditingController(text:'${initialPlan['walkDurationMinutes']??30}');
    bool planActive=initialPlan['active']!=false;
    final effective = TextEditingController(
      text: DateTime.now().toIso8601String().substring(0, 10),
    );
    String applyTo = latest==null?'future_date':'new_only';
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
                setDialog(() {
                  selectedId = value;
                  final selectedPlan=plans.firstWhere((item)=>item['id'].toString()==value);
                  price.text='${selectedPlan['price']}';
                  planName.text=selectedPlan['name']?.toString()??'';
                  walksPerDay.text='${selectedPlan['walksPerDay']??1}';
                  walkDuration.text='${selectedPlan['walkDurationMinutes']??30}';
                  planActive=selectedPlan['active']!=false;
                });
              },
            ),
            const SizedBox(height: 12),
            TextField(controller:planName,decoration:InputDecoration(labelText:_hi?'Plan Name':'Plan name')),
            const SizedBox(height:8),
            TextField(
              controller: price,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: _hi ? 'नई कीमत (₹)' : 'New price (₹)'),
            ),
            const SizedBox(height:8),
            TextField(controller:walksPerDay,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'Walks per day':'Walks per day')),
            const SizedBox(height:8),
            TextField(controller:walkDuration,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'Walk Duration मिनट':'Walk duration minutes')),
            CheckboxListTile(
              contentPadding:EdgeInsets.zero,
              value:planActive,
              title:Text(_hi?'Plan Active':'Plan active'),
              onChanged:(value)=>setDialog(()=>planActive=value??false),
            ),
            const SizedBox(height: 8),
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
                if(scope=='monthly')DropdownMenuItem(value:'next_renewal',child:Text(_hi?'अगले Renewal पर':'Existing customers at next renewal')),
                DropdownMenuItem(value:'future_date',child:Text(_hi?'चुनी तारीख से सभी नई Billing':'All future billing from effective date')),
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
    final newWalks=int.tryParse(walksPerDay.text.trim());
    final newDuration=int.tryParse(walkDuration.text.trim());
    final newName=planName.text.trim();
    final date = DateTime.tryParse(effective.text.trim());
    if (newPrice == null || newPrice < 0 || newWalks==null || newWalks<1 || newWalks>4 || newDuration==null || newDuration<1 || newName.isEmpty || date == null) {
      _message(_hi ? 'कीमत या तारीख सही नहीं है।' : 'Enter a valid price and effective date.');
      return;
    }
    final oldPrice = (plans.firstWhere((item)=>item['id'].toString()==selectedId)['price'] as num).toInt();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_hi?'Publish से पहले पुष्टि':'Confirm pricing publish'),
        content: Text('${plans.firstWhere((item)=>item['id'].toString()==selectedId)['name']}\nOld: ${_money(oldPrice)}  →  New: ${_money(newPrice)}\nPlan: $newName • $newWalks walks/day • $newDuration min • ${planActive?'Active':'Inactive'}\nEffective: ${effective.text}\nScope: $applyTo'),
        actions: [
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'वापस':'Back')),
          FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Confirm':'Confirm')),
        ],
      ),
    );
    if(confirmed!=true)return;
    final updatedPlans=plans.map((item)=>{
      ...item,
      if(item['id'].toString()==selectedId)...{
        'name':newName,
        'price':newPrice,
        'walksPerDay':newWalks,
        'walkDurationMinutes':newDuration,
        'active':planActive,
      },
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
    bool enabled=payload is Map?payload['enabled']==true:false;
    final initial=payload is Map?(payload[method=='per_sunday'?'perSundayPrice':'fixedMonthlyPrice']??0):0;
    final price=TextEditingController(text:'$initial');
    final effective=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(builder:(ctx,setDialog)=>AlertDialog(
      title:Text(_hi?'Sunday Add-on Price':'Sunday Add-on price'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        CheckboxListTile(
          contentPadding:EdgeInsets.zero,
          value:enabled,
          title:Text(_hi?'Sunday Add-on चालू':'Enable Sunday Add-on'),
          onChanged:(value)=>setDialog(()=>enabled=value??false),
        ),
        if(enabled)DropdownButtonFormField<String>(
          value:method,
          items:const[
            DropdownMenuItem(value:'per_sunday',child:Text('Per Sunday')),
            DropdownMenuItem(value:'fixed_monthly',child:Text('Fixed monthly')),
          ],
          onChanged:(value){if(value!=null)setDialog(()=>method=value);},
        ),
        if(enabled)TextField(controller:price,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:method=='per_sunday'?'Price per Sunday ₹':'Monthly add-on ₹')),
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
    if((enabled&&(amount==null||amount<0))||date==null){_message(_hi?'Add-on राशि या तारीख सही नहीं है।':'Enter a valid add-on amount and date.');return;}
    final next=(_versions.where((v)=>v['pricing_scope']=='sunday_addon').fold<int>(0,(m,v){final n=v['version_number'];return n is num&&n.toInt()>m?n.toInt():m;}))+1;
    await _save(()async{
      final draft=await _api.postAuthenticatedJson('/v1/pricing/drafts',{
        'pricingScope':'sunday_addon','versionNumber':next,
        'effectiveAt':'${effective.text.trim()}T00:00:00+05:30',
        'appliesTo':{'customers':'new_only'},
        'payload':{
          'enabled':enabled,
          if(enabled)'pricingMethod':method,
          if(enabled&&method=='per_sunday')'perSundayPrice':amount,
          if(enabled&&method=='fixed_monthly')'fixedMonthlyPrice':amount,
          if(enabled)'eligiblePlans':['monthly_once','monthly_both','monthly_triple','monthly_quad'],
        },
      });
      await _api.postAuthenticatedJson('/v1/pricing/${draft['id']}/publish',{'effectiveAt':'${effective.text.trim()}T00:00:00+05:30','reason':'Sunday Add-on pricing update'});
    });
  }

  DateTime _monthlyPeriodEnd(DateTime start,{int? anchorDay}){
    final nextMonth=DateTime(start.year,start.month+1,1);
    final lastDay=DateTime(nextMonth.year,nextMonth.month+1,0).day;
    final anchor=anchorDay??start.day;
    final nextCycle=DateTime(nextMonth.year,nextMonth.month,anchor>lastDay?lastDay:anchor);
    return nextCycle.subtract(const Duration(days:1));
  }

  String _dateOnly(DateTime value)=>'${value.year.toString().padLeft(4,'0')}-${value.month.toString().padLeft(2,'0')}-${value.day.toString().padLeft(2,'0')}';

  Future<void> _editBillingProfile(Map<String,dynamic> profile) async {
    final next=TextEditingController(text:profile['nextBillingDate']?.toString()??'');
    final due=TextEditingController(text:profile['dueDate']?.toString()??'');
    String arrangement=profile['dueArrangement']?.toString()??'custom';
    final arrangements=['fully_paid','partial_later','month_end','after_completion','specific_date','installments','custom'];
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(
      builder:(context,setDialog)=>AlertDialog(
        title:Text(_hi?'Billing Cycle अपडेट करें':'Update billing cycle'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:next,decoration:const InputDecoration(labelText:'Next billing date YYYY-MM-DD')),
          TextField(controller:due,decoration:const InputDecoration(labelText:'Payment due date YYYY-MM-DD')),
          DropdownButtonFormField<String>(
            value:arrangements.contains(arrangement)?arrangement:'custom',
            items:arrangements.map((item)=>DropdownMenuItem(value:item,child:Text(item.replaceAll('_',' ')))).toList(),
            onChanged:(value){if(value!=null)setDialog(()=>arrangement=value);},
          ),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(_hi?'रद्द':'Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(_hi?'Save':'Save')),
        ],
      ),
    ));
    if(confirmed!=true)return;
    final nextDate=DateTime.tryParse(next.text.trim()),dueDate=due.text.trim().isEmpty?null:DateTime.tryParse(due.text.trim());
    if(nextDate==null||(due.text.trim().isNotEmpty&&dueDate==null)){_message(_hi?'तारीख सही भरें।':'Enter valid billing dates.');return;}
    await _save(()async{
      await _api.postAuthenticatedJson('/v1/billing/profiles',{
        'id':profile['id'],
        'customerId':profile['customerId'],
        'bookingId':profile['bookingId'],
        'joiningDate':profile['joiningDate'],
        'anchorDay':profile['anchorDay'],
        'billingCycle':profile['billingCycle'],
        'nextBillingDate':_dateOnly(nextDate),
        'dueArrangement':arrangement,
        'dueDate':dueDate==null?null:_dateOnly(dueDate),
        'sundayAddonEnabled':profile['sundayAddonEnabled']==true,
        'sundayAddonSnapshot':profile['sundayAddonSnapshot']??{},
        'status':profile['status'],
        'details':profile['details']??{},
        'reason':'Admin renewal date update',
      });
    });
  }

  Map<String,int> _estimateBill({
    required String bookingType,
    required Map<String,dynamic> plan,
    required DateTime start,
    required DateTime end,
    required bool sundayAddon,
  }){
    final unit=(plan['price'] as num?)?.toInt()??0;
    if(bookingType=='monthly'){
      var addon=0;
      if(sundayAddon){
        final version=_latestVersion('sunday_addon');
        final payload=version?['payload'];
        if(payload is Map&&payload['enabled']==true&&
          (payload['eligiblePlans'] is List)&&
          (payload['eligiblePlans'] as List).contains(plan['id'])){
          if(payload['pricingMethod']=='per_sunday'){
            var sundays=0;
            for(var day=DateTime(start.year,start.month,start.day);!day.isAfter(end);day=day.add(const Duration(days:1))){
              if(day.weekday==DateTime.sunday)sundays++;
            }
            addon=((payload['perSundayPrice'] as num?)?.toInt()??0)*sundays;
          }else{
            addon=(payload['fixedMonthlyPrice'] as num?)?.toInt()??0;
          }
        }
      }
      return {'planPrice':unit,'sundayAddon':addon,'billableDays':0,'finalEstimate':unit+addon};
    }
    final days=end.difference(DateTime(start.year,start.month,start.day)).inDays+1;
    final excluded=<String>{};
    for(final holiday in _holidays){
      if(holiday['active']!=true||holiday['holidayType']!='additional'||holiday['isServiceDay']==true)continue;
      final applicable=holiday['applicableBookingTypes'];
      if(applicable is List&&!applicable.contains('temporary'))continue;
      final date=DateTime.tryParse(holiday['date']?.toString()??'');
      if(date==null||date.isBefore(DateTime(start.year,start.month,start.day))||date.isAfter(DateTime(end.year,end.month,end.day))||date.weekday==DateTime.sunday)continue;
      excluded.add(_dateOnly(date));
    }
    final billable=(days-excluded.length).clamp(0,days);
    final standardVersion=_latestVersion('standard_rate');
    final standardPayload=standardVersion?['payload'];
    final standardRate=standardPayload is Map?(standardPayload['perWalkRate'] as num?)?.toInt()??100:100;
    final standardDuration=standardPayload is Map?(standardPayload['walkDurationMinutes'] as num?)?.toInt()??30:30;
    final planDuration=(plan['walkDurationMinutes'] as num?)?.toInt()??30;
    final walks=(plan['walksPerDay'] as num?)?.toInt()??1;
    final standardDaily=standardDuration==planDuration?standardRate*walks:0;
    final packageSavings=standardDaily>unit?(standardDaily-unit)*billable:0;
    return {'planPrice':unit,'sundayAddon':0,'billableDays':billable,'standardDailyValue':standardDaily,'packageSavings':packageSavings,'finalEstimate':billable*unit};
  }

  Future<void> _createBill() async {
    if(widget.data.customers.isEmpty){_message(_hi?'पहले ग्राहक जोड़ें।':'Add a customer first.');return;}
    String bookingType='monthly';
    String customerId=widget.data.customers.first.id;
    String bookingId='';
    String planId='';
    bool sundayAddon=false;
    final today=DateTime.now();
    final start=TextEditingController(text:_dateOnly(today));
    final end=TextEditingController(text:_dateOnly(_monthlyPeriodEnd(today)));
    final due=TextEditingController();
    final coupon=TextEditingController();
    final initialReceived=TextEditingController();
    final initialCash=TextEditingController();
    final initialUpi=TextEditingController();
    final initialReference=TextEditingController();
    final initialPaymentDate=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    bool collectInitialPayment=false;
    String initialPaymentMethod='cash';
    final monthlyVersion=_latestVersion('monthly');
    final temporaryVersion=_latestVersion('temporary');
    List<Map<String,dynamic>> plans=[];
    String? pricingVersionId;
    void setPlans(){
      final version=bookingType=='monthly'?monthlyVersion:temporaryVersion;
      pricingVersionId=version?['id']?.toString();
      final payload=version?['payload'];
      plans=payload is Map&&payload['plans'] is List?_maps(payload['plans']).where((item)=>item['active']!=false).toList():[];
      if(plans.isNotEmpty){
        planId=plans.first['id'].toString();
      }else{
        planId='';
      }
    }
    setPlans();
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(ctx,setDialog){
        final customer=widget.data.customers.firstWhere((item)=>item.id==customerId);
        final customerBookings=widget.data.bookings.where((item)=>item.customerId==customerId&&item.isOpen).toList();
        return AlertDialog(
          title:Text(_hi?'नया Bill बनाएं':'Generate bill'),
          content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
            DropdownButtonFormField<String>(
              value:bookingType,
              items:const[
                DropdownMenuItem(value:'monthly',child:Text('Monthly Membership')),
                DropdownMenuItem(value:'temporary',child:Text('Temporary Booking')),
              ],
              onChanged:(value){
                if(value==null)return;
                setDialog((){
                  bookingType=value;
                  setPlans();
                  sundayAddon=false;
                  final parsed=DateTime.tryParse(start.text)??today;
                  end.text=bookingType=='monthly'
                      ? _dateOnly(_monthlyPeriodEnd(parsed))
                      : _dateOnly(parsed);
                });
              },
            ),
            const SizedBox(height:8),
            DropdownButtonFormField<String>(
              value:customerId,
              isExpanded:true,
              items:widget.data.customers.map((item)=>DropdownMenuItem(value:item.id,child:Text('${item.name} • ${item.phone}',overflow:TextOverflow.ellipsis))).toList(),
              onChanged:(value){
                if(value==null)return;
                setDialog((){
                  customerId=value;
                  bookingId='';
                });
              },
              decoration:InputDecoration(labelText:_hi?'ग्राहक':'Customer'),
            ),
            const SizedBox(height:8),
            DropdownButtonFormField<String>(
              value:bookingId.isEmpty?'':bookingId,
              isExpanded:true,
              decoration:InputDecoration(labelText:_hi?'Booking *':'Booking *'),
              items:[
                DropdownMenuItem(value:'',child:Text(_hi?'Booking लिंक न करें':'No booking link')),
                ...customerBookings.map((item)=>DropdownMenuItem(value:item.id,child:Text('${item.billingPlan} • ${_dateOnly(item.startDate)}'))),
              ],
              onChanged:(value) async {
                final selectedId=value??'';
                setDialog(()=>bookingId=selectedId);
                if(selectedId.isEmpty)return;
                final selectedBooking=customerBookings.firstWhere((item)=>item.id==selectedId);
                var cycleStart=selectedBooking.startDate;
                var anchorDay=cycleStart.day;
                if(bookingType=='monthly'){
                  try{
                    final profileResult=await _api.getAuthenticatedJson('/v1/billing/profiles?customerId=${Uri.encodeComponent(customerId)}');
                    final profiles=_maps(profileResult['profiles']);
                    Map<String,dynamic>? profile;
                    for(final item in profiles){if(item['bookingId']==selectedId){profile=item;break;}}
                    if(profile!=null){
                      final nextDate=DateTime.tryParse(profile['nextBillingDate']?.toString()??'');
                      if(nextDate!=null)cycleStart=nextDate;
                      if(profile['anchorDay'] is num)anchorDay=(profile['anchorDay'] as num).toInt();
                    }
                  }catch(_){}
                  setDialog((){
                    start.text=_dateOnly(cycleStart);
                    end.text=_dateOnly(_monthlyPeriodEnd(cycleStart,anchorDay:anchorDay));
                  });
                }else{
                  setDialog((){
                    start.text=_dateOnly(cycleStart);
                    end.text=_dateOnly(cycleStart);
                  });
                }
              },
            ),
            const SizedBox(height:8),
            DropdownButtonFormField<String>(
              value:plans.any((item)=>item['id'].toString()==planId)?planId:null,
              isExpanded:true,
              decoration:InputDecoration(labelText:_hi?'Published Plan':'Published plan'),
              items:plans.map((item)=>DropdownMenuItem(value:item['id'].toString(),child:Text('${item['name']??item['id']} • ${_money(item['price'])}'))).toList(),
              onChanged:(value)=>setDialog(()=>planId=value??''),
            ),
            const SizedBox(height:8),
            TextField(controller:start,onChanged:(_)=>setDialog((){}),decoration:InputDecoration(labelText:_hi?'Billing Start (YYYY-MM-DD)':'Billing start (YYYY-MM-DD)')),
            TextField(controller:end,onChanged:(_)=>setDialog((){}),decoration:InputDecoration(labelText:_hi?'Billing End (YYYY-MM-DD)':'Billing end (YYYY-MM-DD)')),
            TextField(controller:due,decoration:InputDecoration(labelText:_hi?'Payment Due Date (optional)':'Payment due date (optional)')),
            if(bookingType=='monthly')
              CheckboxListTile(
                contentPadding:EdgeInsets.zero,
                value:sundayAddon,
                title:Text(_hi?'Sunday Add-on चुनें':'Opt in to Sunday Add-on'),
                onChanged:(value)=>setDialog(()=>sundayAddon=value??false),
              ),
            TextField(controller:coupon,decoration:InputDecoration(labelText:_hi?'Coupon Code (वैकल्पिक)':'Coupon code (optional)')),
            if(plans.any((item)=>item['id'].toString()==planId)&&DateTime.tryParse(start.text)!=null&&DateTime.tryParse(end.text)!=null&&!DateTime.parse(end.text).isBefore(DateTime.parse(start.text)))
              Builder(builder:(context){
                final estimate=_estimateBill(
                  bookingType:bookingType,
                  plan:plans.firstWhere((item)=>item['id'].toString()==planId),
                  start:DateTime.parse(start.text),
                  end:DateTime.parse(end.text),
                  sundayAddon:sundayAddon,
                );
                return Card(
                  color:const Color(0xFFFFF0E2),
                  child:Padding(padding:const EdgeInsets.all(12),child:Column(children:[
                    _invoiceRow('Plan price',_money(estimate['planPrice'])),
                    if(bookingType=='temporary')_invoiceRow('Billable days',estimate['billableDays'].toString()),
                    if(bookingType=='temporary'&&(estimate['standardDailyValue']??0)>0)_invoiceRow('Standard daily value',_money(estimate['standardDailyValue'])),
                    if(bookingType=='temporary'&&(estimate['packageSavings']??0)>0)_invoiceRow('Package savings',_money(estimate['packageSavings'])),
                    if(bookingType=='monthly'&&sundayAddon)_invoiceRow('Sunday Add-on (estimate)',_money(estimate['sundayAddon'])),
                    const Divider(),
                    _invoiceRow(_hi?'अनुमानित Bill':'Estimated bill',_money(estimate['finalEstimate'])),
                    Text(_hi?'अंतिम कीमत Backend की Holiday और Discount जाँच के बाद Confirm होगी।':'Final amount is confirmed by the backend after holiday and discount validation.',style:Theme.of(ctx).textTheme.bodySmall),
                  ])),
                );
              }),
            if(pricingVersionId==null)
              Padding(padding:const EdgeInsets.only(top:8),child:Text(_hi?'इस Booking Type के लिए Published Pricing Version नहीं है। पहले Plans में Price Publish करें।':'No published pricing version for this booking type. Publish a price in Plans first.',style:const TextStyle(color:Colors.red))),
            const SizedBox(height:8),
            Text('${customer.name} • ${customer.phone}',style:Theme.of(ctx).textTheme.bodySmall),
            CheckboxListTile(
              contentPadding:EdgeInsets.zero,
              value:collectInitialPayment,
              title:Text(_hi?'अभी मिली हुई Payment भी साथ में दर्ज करें':'Record payment received now'),
              subtitle:Text(_hi?'केवल वास्तव में मिली रकम भरें।':'Enter only money actually received.'),
              onChanged:(value)=>setDialog(()=>collectInitialPayment=value??false),
            ),
            if(collectInitialPayment)...[
              TextField(controller:initialReceived,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'अभी प्राप्त राशि ₹':'Amount received now ₹')),
              TextField(controller:initialPaymentDate,decoration:const InputDecoration(labelText:'Payment date YYYY-MM-DD')),
              DropdownButtonFormField<String>(
                value:initialPaymentMethod,
                items:const[
                  DropdownMenuItem(value:'cash',child:Text('Cash')),
                  DropdownMenuItem(value:'upi',child:Text('UPI')),
                  DropdownMenuItem(value:'cash_upi',child:Text('Cash + UPI')),
                  DropdownMenuItem(value:'other',child:Text('Other')),
                ],
                onChanged:(value){if(value!=null)setDialog(()=>initialPaymentMethod=value);},
              ),
              if(initialPaymentMethod=='cash_upi')...[
                TextField(controller:initialCash,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'Cash राशि':'Cash amount')),
                TextField(controller:initialUpi,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'UPI राशि':'UPI amount')),
              ],
              if(initialPaymentMethod=='upi'||initialPaymentMethod=='cash_upi')
                TextField(controller:initialReference,decoration:InputDecoration(labelText:_hi?'UPI Reference (वैकल्पिक)':'UPI reference (optional)')),
            ],
            Text(_hi?'Payment तभी दर्ज होगी जब आप ऊपर वास्तविक प्राप्त राशि भरेंगे।':'No payment is recorded unless you enter an actual amount received above.',style:Theme.of(ctx).textTheme.bodySmall),
          ])),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
            FilledButton(
              onPressed:pricingVersionId==null||planId.isEmpty||bookingId.isEmpty?null:()=>Navigator.pop(dialogContext,true),
              child:Text(_hi?'Generate Bill':'Generate bill'),
            ),
          ],
        );
      },
    ));
    if(confirmed!=true)return;
    final startDate=DateTime.tryParse(start.text.trim()),endDate=DateTime.tryParse(end.text.trim());
    if(startDate==null||endDate==null||endDate.isBefore(startDate)){_message(_hi?'Billing तारीखें सही भरें।':'Enter a valid billing date range.');return;}
    final dueDate=due.text.trim().isEmpty?null:DateTime.tryParse(due.text.trim());
    if(due.text.trim().isNotEmpty&&dueDate==null){_message(_hi?'Due Date सही नहीं है।':'Enter a valid due date.');return;}
    final receivedAmount=collectInitialPayment?int.tryParse(initialReceived.text.trim()):null;
    final paidDate=collectInitialPayment?DateTime.tryParse(initialPaymentDate.text.trim()):null;
    final cashAmount=int.tryParse(initialCash.text.trim())??0;
    final upiAmount=int.tryParse(initialUpi.text.trim())??0;
    if(collectInitialPayment&&(receivedAmount==null||receivedAmount<=0||paidDate==null||
      (initialPaymentMethod=='cash_upi'&&cashAmount+upiAmount!=receivedAmount))){
      _message(_hi?'प्राप्त राशि, तारीख और Cash/UPI विभाजन सही भरें।':'Enter a valid received amount, payment date and matching Cash/UPI split.');
      return;
    }
    final customer=widget.data.customers.firstWhere((item)=>item.id==customerId);
    final selectedPlan=plans.firstWhere((item)=>item['id'].toString()==planId);
    await _save(()async{
      final result=await _api.postAuthenticatedJson('/v1/billing/bills',{
        'customerId':customerId,
        if(bookingId.isNotEmpty)'bookingId':bookingId,
        'bookingType':bookingType,
        'pricingVersionId':pricingVersionId,
        'planId':planId,
        'billingPeriodStart':_dateOnly(startDate),
        'billingPeriodEnd':_dateOnly(endDate),
        if(dueDate!=null)'dueDate':_dateOnly(dueDate),
        'sundayAddonSelected':sundayAddon,
        if(coupon.text.trim().isNotEmpty)'couponCode':coupon.text.trim(),
        if(collectInitialPayment)'initialPayment':{
          'id':'payment-$bookingId-${_dateOnly(startDate)}',
          'amount':receivedAmount,
          'paymentMethod':initialPaymentMethod,
          'cashAmount':initialPaymentMethod=='cash'?receivedAmount:cashAmount,
          'upiAmount':initialPaymentMethod=='upi'?receivedAmount:upiAmount,
          'paidAt':paidDate!.toIso8601String(),
          if(initialReference.text.trim().isNotEmpty)'reference':initialReference.text.trim(),
          'idempotencyKey':'initial-payment:$bookingId:${_dateOnly(startDate)}',
        },
        'snapshot':{
          'customerName':customer.name,
          'customerPhone':customer.phone,
          'petName':customer.petName,
          'planName':selectedPlan['name']??planId,
        },
      });
      if(!mounted)return;
      await _load();
      _message('${_hi?'Bill बन गया':'Bill generated'}: ${result['invoiceNumber']} • ${_hi?'प्राप्त':'Received'} ${_money(result['receivedAmount'])} • ${_hi?'बाकी':'Outstanding'} ${_money(result['outstandingAmount'])}');
    });
  }

  Future<void> _showInvoice(Map<String,dynamic> bill) async {
    try {
      final result=await _api.getAuthenticatedJson('/v1/billing/invoices/${Uri.encodeComponent(bill['id'].toString())}');
      if(!mounted)return;
      final invoice=Map<String,dynamic>.from(result['invoice'] as Map);
      final action=await showDialog<String>(context:context,builder:(dialogContext)=>AlertDialog(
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
          OutlinedButton.icon(onPressed:()=>Navigator.pop(dialogContext,'save'),icon:const Icon(Icons.download_outlined),label:Text(_hi?'PDF सेव':'Save PDF')),
          FilledButton.icon(onPressed:()=>Navigator.pop(dialogContext,'share'),icon:const Icon(Icons.share_outlined),label:Text(_hi?'शेयर':'Share')),
        ],
      ));
      if(action!=null&&mounted)await _exportInvoice(invoice,action);
    }catch(error){
      _message(error.toString().replaceFirst('Exception: ',''));
    }
  }

  Future<void> _exportInvoice(Map<String,dynamic> invoice,String action) async {
    try{
      final pdf=pw.Document();
      final snapshot=invoice['snapshot'] is Map?Map<String,dynamic>.from(invoice['snapshot'] as Map):<String,dynamic>{};
      final payments=_maps(invoice['payments']);
      final adjustments=_maps(invoice['adjustments']);
      pdf.addPage(pw.MultiPage(
        pageFormat:PdfPageFormat.a4,
        margin:const pw.EdgeInsets.all(30),
        build:(_)=>[
          pw.Container(
            padding:const pw.EdgeInsets.all(18),
            decoration:pw.BoxDecoration(
              color:PdfColor.fromHex('#FFF0E2'),
              border:pw.Border.all(color:PdfColor.fromHex('#F47B20')),
              borderRadius:pw.BorderRadius.circular(10),
            ),
            child:pw.Column(crossAxisAlignment:pw.CrossAxisAlignment.start,children:[
              pw.Text('DOJO WALK',style:pw.TextStyle(fontSize:24,fontWeight:pw.FontWeight.bold,color:PdfColor.fromHex('#F47B20'))),
              pw.SizedBox(height:5),
              pw.Text('INVOICE / RECEIPT',style:pw.TextStyle(fontSize:13,fontWeight:pw.FontWeight.bold)),
              pw.SizedBox(height:8),
              pw.Text(invoice['invoiceNumber']?.toString()??'',style:pw.TextStyle(fontSize:16,fontWeight:pw.FontWeight.bold)),
              pw.Text('Customer: ${invoice['customerName']??invoice['customerId']}'),
              pw.Text('Phone: ${invoice['customerPhone']??'—'}   Pet: ${invoice['petName']??'—'}'),
              pw.Text('Booking ID: ${invoice['bookingId']??'—'}'),
              pw.Text('Billing period: ${_date(invoice['billingPeriodStart'])} - ${_date(invoice['billingPeriodEnd'])}'),
              pw.Text('Invoice date: ${_date(invoice['invoiceDate'])}   Due date: ${_date(invoice['dueDate'])}'),
            ]),
          ),
          pw.SizedBox(height:16),
          pw.Table.fromTextArray(
            headers:['Description','Amount'],
            data:[
              [snapshot['planName']?.toString()??'Plan',_money(invoice['originalAmount'])],
              if(snapshot['bookingType']=='temporary') ['Billable days',snapshot['billableDays']?.toString()??'—'],
              if(snapshot['bookingType']=='temporary') ['Daily package price',_money(snapshot['unitPrice'])],
              if(snapshot['bookingType']=='temporary'&&(snapshot['standardDailyValue']??0)>0) ['Standard daily value',_money(snapshot['standardDailyValue'])],
              if(snapshot['bookingType']=='temporary'&&(snapshot['packageSavingsTotal']??0)>0) ['Package savings',_money(snapshot['packageSavingsTotal'])],
              ['Sunday Add-on',_money(invoice['sundayAddonAmount'])],
              ['Discount','-${_money(invoice['discountAmount'])}'],
              ['Final Bill',_money(invoice['finalAmount'])],
              ['Amount Received',_money(invoice['receivedAmount'])],
              ['Refunded',_money(invoice['refundedAmount'])],
              ['Outstanding',_money(invoice['outstandingAmount'])],
            ],
            headerDecoration:pw.BoxDecoration(color:PdfColor.fromHex('#F47B20')),
            headerStyle:pw.TextStyle(color:PdfColors.white,fontWeight:pw.FontWeight.bold),
            cellStyle:const pw.TextStyle(fontSize:10),
            cellPadding:const pw.EdgeInsets.all(7),
            border:pw.TableBorder.all(color:PdfColor.fromHex('#E5E5E5'),width:.5),
          ),
          pw.SizedBox(height:16),
          pw.Text('PAYMENT HISTORY',style:pw.TextStyle(fontSize:12,fontWeight:pw.FontWeight.bold,color:PdfColor.fromHex('#F47B20'))),
          if(payments.isEmpty)pw.Text('No payment recorded.')
          else pw.Table.fromTextArray(
            headers:['Date','Method','Amount','Reference'],
            data:payments.map((p)=>[_date(p['paidAt']),p['method']?.toString()??'',_money(p['amount']),p['reference']?.toString()??'—']).toList(),
            headerDecoration:pw.BoxDecoration(color:PdfColor.fromHex('#475569')),
            headerStyle:pw.TextStyle(color:PdfColors.white,fontWeight:pw.FontWeight.bold),
            cellStyle:const pw.TextStyle(fontSize:9),
            cellPadding:const pw.EdgeInsets.all(6),
          ),
          if(adjustments.isNotEmpty)...[
            pw.SizedBox(height:16),
            pw.Text('ADJUSTMENTS / REFUNDS',style:pw.TextStyle(fontSize:12,fontWeight:pw.FontWeight.bold,color:PdfColor.fromHex('#F47B20'))),
            pw.Table.fromTextArray(
              headers:['Type','Amount','Reason'],
              data:adjustments.map((a)=>[a['type']?.toString()??'',_money(a['amount']),a['reason']?.toString()??'']).toList(),
              cellStyle:const pw.TextStyle(fontSize:9),
              cellPadding:const pw.EdgeInsets.all(6),
            ),
          ],
          pw.SizedBox(height:20),
          pw.Center(child:pw.Text('Thank you for choosing DOJO WALK!',style:pw.TextStyle(fontWeight:pw.FontWeight.bold,color:PdfColor.fromHex('#F47B20')))),
        ],
      ));
      final bytes=await pdf.save();
      final safe=(invoice['invoiceNumber']?.toString()??'invoice').replaceAll(RegExp(r'[^A-Za-z0-9_-]'),'_');
      final fileName='DOJO-WALK-$safe.pdf';
      if(action=='save'){
        final path=await FilePicker.platform.saveFile(
          dialogTitle:_hi?'Invoice PDF फोन में सेव करें':'Save invoice PDF',
          fileName:fileName,
          type:FileType.custom,
          allowedExtensions:['pdf'],
          bytes:bytes,
        );
        if(path!=null&&mounted)_message(_hi?'Invoice PDF सेव हो गई।':'Invoice PDF saved.');
      }else{
        await Share.shareXFiles([XFile.fromData(bytes,mimeType:'application/pdf',name:fileName)],text:'DOJO WALK Invoice ${invoice['invoiceNumber']}',subject:'DOJO WALK Invoice');
      }
    }catch(error){
      _message(error.toString().replaceFirst('Exception: ',''));
    }
  }

  Widget _invoiceRow(String title,String value)=>Padding(
    padding:const EdgeInsets.symmetric(vertical:3),
    child:Row(children:[Expanded(child:Text(title)),Text(value,style:const TextStyle(fontWeight:FontWeight.w600))]),
  );

  Future<void> _cancelBill(Map<String,dynamic> bill) async {
    final reason=TextEditingController();
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(_hi?'Bill Cancel करें':'Cancel bill'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(_hi?'यह Bill Cancel हो जाएगा। यदि Payment मिला है तो पहले Refund दर्ज करें।':'This bill will be cancelled. If payment was received, record a refund first.'),
        TextField(controller:reason,maxLines:2,decoration:InputDecoration(labelText:_hi?'कारण अनिवार्य':'Reason (required)')),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(_hi?'वापस':'Back')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(_hi?'Cancel Bill':'Cancel bill')),
      ],
    ));
    if(confirmed!=true)return;
    if(reason.text.trim().isEmpty){_message(_hi?'कारण दर्ज करें।':'Enter a cancellation reason.');return;}
    await _save(()async{
      await _api.postAuthenticatedJson('/v1/billing/bills/${Uri.encodeComponent(bill['id'].toString())}/cancel',{'reason':reason.text.trim()});
    });
  }

  Future<void> _recordAdjustment(Map<String,dynamic> bill) async {
    final amount=TextEditingController();
    final reason=TextEditingController();
    String type='refund';
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(
      builder:(context,setDialog)=>AlertDialog(
        title:Text(_hi?'Adjustment / Refund':'Adjustment / refund'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          DropdownButtonFormField<String>(
            value:type,
            items:const[
              DropdownMenuItem(value:'credit',child:Text('Credit adjustment')),
              DropdownMenuItem(value:'debit',child:Text('Debit adjustment')),
              DropdownMenuItem(value:'refund',child:Text('Refund')),
              DropdownMenuItem(value:'reversal',child:Text('Reverse adjustment')),
            ],
            onChanged:(value){if(value!=null)setDialog(()=>type=value);},
          ),
          TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'राशि ₹':'Amount ₹')),
          TextField(controller:reason,maxLines:2,decoration:InputDecoration(labelText:_hi?'कारण अनिवार्य':'Reason (required)')),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(_hi?'रद्द':'Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(_hi?'Confirm':'Confirm')),
        ],
      ),
    ));
    if(confirmed!=true)return;
    final value=int.tryParse(amount.text.trim());
    if(value==null||value<=0||reason.text.trim().isEmpty){_message(_hi?'राशि और कारण दर्ज करें।':'Enter a valid amount and reason.');return;}
    final id='adjustment-${DateTime.now().microsecondsSinceEpoch}';
    await _save(()async{
      await _api.postAuthenticatedJson('/v1/billing/adjustments',{
        'id':id,'billId':bill['id'],'adjustmentType':type,'amount':value,
        'reason':reason.text.trim(),'idempotencyKey':id,'payload':{'source':'billing_admin'},
      });
    });
  }

  Future<void> _changeDueDate(Map<String,dynamic> bill) async {
    final due=TextEditingController(text:_date(bill['dueDate'])=='—'?'':_date(bill['dueDate']));
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(_hi?'Payment Due Date बदलें':'Change payment due date'),
      content:TextField(controller:due,decoration:const InputDecoration(labelText:'YYYY-MM-DD')),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(_hi?'रद्द':'Cancel')),
        TextButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(_hi?'सेव':'Save')),
      ],
    ));
    if(confirmed!=true)return;
    final value=due.text.trim();
    if(value.isNotEmpty&&DateTime.tryParse(value)==null){_message(_hi?'Due Date सही नहीं है।':'Enter a valid due date.');return;}
    await _save(()async{
      await _api.postAuthenticatedJson('/v1/billing/bills/${Uri.encodeComponent(bill['id'].toString())}/due-date',{'dueDate':value.isEmpty?null:value,'reason':'Admin due-date update'});
    });
  }

  Future<void> _recordPayment(Map<String,dynamic> bill) async {
    final amount=TextEditingController();
    final cash=TextEditingController();
    final upi=TextEditingController();
    final reference=TextEditingController();
    final paymentDate=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    String method='cash';
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(context,setDialog)=>AlertDialog(
        title:Text(_hi?'Payment दर्ज करें':'Record payment'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          Text('Outstanding: ${_money(bill['outstandingAmount'])}'),
          TextField(controller:amount,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:_hi?'प्राप्त राशि':'Amount received')),
          TextField(controller:paymentDate,decoration:const InputDecoration(labelText:'Payment date YYYY-MM-DD')),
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
          if(method=='upi'||method=='cash_upi')
            TextField(controller:reference,decoration:InputDecoration(labelText:_hi?'UPI Reference (वैकल्पिक)':'UPI reference (optional)')),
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
    final paidDate=DateTime.tryParse(paymentDate.text.trim());
    if(received==null||received<=0||paidDate==null||(method=='cash_upi'&&cashAmount+upiAmount!=received)){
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
        if(reference.text.trim().isNotEmpty)'reference':reference.text.trim(),
        'paidAt':paidDate.toIso8601String(),
      });
    });
  }

  Future<void> _createDiscount() async {
    final value=TextEditingController(text:'10');
    final max=TextEditingController();
    final minimum=TextEditingController();
    final expiry=TextEditingController();
    final startDate=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    final id='discount-${DateTime.now().microsecondsSinceEpoch}';
    String type='percentage',scope='temporary',plan='all';
    bool firstTimeOnly=false;
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(context,setDialog)=>AlertDialog(
        title:Text(_hi?'Discount Rate जोड़ें':'Add discount rate'),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          DropdownButtonFormField<String>(value:scope,items:const[
            DropdownMenuItem(value:'monthly',child:Text('Monthly')),
            DropdownMenuItem(value:'temporary',child:Text('Temporary')),
          ],onChanged:(v){if(v!=null)setDialog(()=>{scope=v;plan='all';});}),
          DropdownButtonFormField<String>(value:plan,items:[
            DropdownMenuItem(value:'all',child:Text(_hi?'सभी Plans':'All plans')),
            ..._defaultPlans(scope).map((item)=>DropdownMenuItem(value:item['id'].toString(),child:Text(item['name'].toString()))),
          ],onChanged:(v){if(v!=null)setDialog(()=>plan=v);}),
          DropdownButtonFormField<String>(value:type,items:const[
            DropdownMenuItem(value:'percentage',child:Text('Percentage')),
            DropdownMenuItem(value:'fixed',child:Text('Fixed amount')),
          ],onChanged:(v){if(v!=null)setDialog(()=>type=v);}),
          TextField(controller:value,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:type=='percentage'?'Discount %':'Discount amount ₹')),
          TextField(controller:max,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Maximum discount ₹ (optional)')),
          TextField(controller:minimum,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Minimum bill ₹ (optional)')),
          TextField(controller:startDate,decoration:const InputDecoration(labelText:'Start date YYYY-MM-DD')),
          TextField(controller:expiry,decoration:const InputDecoration(labelText:'Expiry date YYYY-MM-DD (optional)')),
          CheckboxListTile(
            contentPadding:EdgeInsets.zero,
            value:firstTimeOnly,
            title:Text(_hi?'केवल First-time Customer':'First-time customers only'),
            onChanged:(v)=>setDialog(()=>firstTimeOnly=v??false),
          ),
        ])),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Save':'Save')),
        ],
      ),
    ));
    if(confirmed!=true)return;
    final entered=int.tryParse(value.text.trim());
    final maximum=max.text.trim().isEmpty?null:int.tryParse(max.text.trim());
    final minimumBill=minimum.text.trim().isEmpty?null:int.tryParse(minimum.text.trim());
    final startsAt=DateTime.tryParse(startDate.text.trim());
    final expiresAt=expiry.text.trim().isEmpty?null:DateTime.tryParse(expiry.text.trim());
    if(entered==null||entered<=0||startsAt==null||(type=='percentage'&&entered>100)||
      (max.text.trim().isNotEmpty&&(maximum==null||maximum<0))||
      (minimum.text.trim().isNotEmpty&&(minimumBill==null||minimumBill<0))||
      (expiry.text.trim().isNotEmpty&&expiresAt==null)){
      _message(_hi?'Discount value सही नहीं है।':'Invalid discount configuration.');
      return;
    }
    await _save(() async {
      await _api.postAuthenticatedJson('/v1/billing/discounts',{
        'id':id,'status':startsAt.isAfter(DateTime.now())?'scheduled':'active',
        'effectiveAt':'${_dateOnly(startsAt)}T00:00:00+05:30',
        if(expiresAt!=null)'expiresAt':'${_dateOnly(expiresAt)}T23:59:59+05:30',
        'config':{
          'discountType':type,
          'discountValue':type=='percentage'?entered*100:entered,
          'maximumDiscount':maximum,
          'minimumBill':minimumBill,
          'bookingTypes':[scope],
          if(plan!='all')'planIds':[plan],
          'firstTimeOnly':firstTimeOnly,
        },
      });
    });
  }

  Future<void> _createCoupon() async {
    final code=TextEditingController();
    final value=TextEditingController(text:'10');
    final maximum=TextEditingController();
    final minimum=TextEditingController();
    final expiry=TextEditingController();
    final startDate=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    final usage=TextEditingController();
    final perCustomer=TextEditingController(text:'1');
    String type='percentage',scope='all';
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(context,setDialog)=>AlertDialog(
        title:Text(_hi?'Coupon जोड़ें':'Add coupon'),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:code,decoration:const InputDecoration(labelText:'Coupon code')),
          DropdownButtonFormField<String>(value:scope,items:const[
            DropdownMenuItem(value:'all',child:Text('All booking types')),
            DropdownMenuItem(value:'monthly',child:Text('Monthly')),
            DropdownMenuItem(value:'temporary',child:Text('Temporary')),
          ],onChanged:(v){if(v!=null)setDialog(()=>scope=v);}),
          DropdownButtonFormField<String>(value:type,items:const[
            DropdownMenuItem(value:'percentage',child:Text('Percentage')),
            DropdownMenuItem(value:'fixed',child:Text('Fixed amount')),
          ],onChanged:(v){if(v!=null)setDialog(()=>type=v);}),
          TextField(controller:value,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Discount value')),
          TextField(controller:maximum,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Maximum discount ₹ (optional)')),
          TextField(controller:minimum,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Minimum bill ₹ (optional)')),
          TextField(controller:startDate,decoration:const InputDecoration(labelText:'Start date YYYY-MM-DD')),
          TextField(controller:expiry,decoration:const InputDecoration(labelText:'Expiry date YYYY-MM-DD (optional)')),
          TextField(controller:usage,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Total usage limit (optional)')),
          TextField(controller:perCustomer,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Per-customer limit')),
        ])),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Save':'Save')),
        ],
      ),
    ));
    if(confirmed!=true)return;
    final discount=int.tryParse(value.text.trim());
    final maxDiscount=maximum.text.trim().isEmpty?null:int.tryParse(maximum.text.trim());
    final minBill=minimum.text.trim().isEmpty?null:int.tryParse(minimum.text.trim());
    final starts=DateTime.tryParse(startDate.text.trim());
    final expires=expiry.text.trim().isEmpty?null:DateTime.tryParse(expiry.text.trim());
    final usageLimit=usage.text.trim().isEmpty?null:int.tryParse(usage.text.trim());
    final customerLimit=perCustomer.text.trim().isEmpty?null:int.tryParse(perCustomer.text.trim());
    if(code.text.trim().isEmpty||discount==null||discount<=0||starts==null||(type=='percentage'&&discount>100)||
      (maximum.text.trim().isNotEmpty&&(maxDiscount==null||maxDiscount<0))||
      (minimum.text.trim().isNotEmpty&&(minBill==null||minBill<0))||
      (expiry.text.trim().isNotEmpty&&expires==null)||
      (usage.text.trim().isNotEmpty&&(usageLimit==null||usageLimit<1))||
      (perCustomer.text.trim().isNotEmpty&&(customerLimit==null||customerLimit<1))){
      _message(_hi?'Coupon विवरण सही नहीं है।':'Enter valid coupon details.');
      return;
    }
    await _save(() async {
      await _api.postAuthenticatedJson('/v1/billing/coupons',{
        'id':'coupon-${DateTime.now().microsecondsSinceEpoch}',
        'code':code.text.trim(),
        'discountType':type,
        'discountValue':type=='percentage'?discount*100:discount,
        'maximumDiscount':maxDiscount,
        'minimumBill':minBill??0,
        'startsAt':'${_dateOnly(starts)}T00:00:00+05:30',
        if(expires!=null)'expiresAt':'${_dateOnly(expires)}T23:59:59+05:30',
        'usageLimit':usageLimit,
        'perCustomerLimit':customerLimit,
        'status':starts.isAfter(DateTime.now())?'scheduled':'active',
        'eligibility':{'bookingTypes':scope=='all'?['monthly','temporary']:[scope]},
      });
    });
  }

  Future<void> _createHoliday() async {
    final date=TextEditingController(text:DateTime.now().toIso8601String().substring(0,10));
    final name=TextEditingController();
    final reason=TextEditingController();
    String type='additional',scope='temporary';
    bool serviceDay=false;
    final confirmed=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
      builder:(ctx,setDialog)=>AlertDialog(
        title:Text(_hi?'Holiday / Service Day जोड़ें':'Add holiday / service day'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          TextField(controller:name,decoration:InputDecoration(labelText:_hi?'नाम':'Name')),
          TextField(controller:date,decoration:const InputDecoration(labelText:'Date YYYY-MM-DD')),
          TextField(controller:reason,decoration:InputDecoration(labelText:_hi?'कारण (वैकल्पिक)':'Reason (optional)')),
          DropdownButtonFormField<String>(
            value:type,
            items:const[
              DropdownMenuItem(value:'additional',child:Text('Additional non-service holiday')),
              DropdownMenuItem(value:'special_service',child:Text('Special service day')),
            ],
            onChanged:(v){if(v!=null)setDialog(()=>type=v);},
          ),
          DropdownButtonFormField<String>(
            value:scope,
            items:const[
              DropdownMenuItem(value:'temporary',child:Text('Temporary bookings')),
              DropdownMenuItem(value:'monthly',child:Text('Monthly memberships')),
              DropdownMenuItem(value:'both',child:Text('Both booking types')),
            ],
            onChanged:(v){if(v!=null)setDialog(()=>scope=v);},
          ),
          CheckboxListTile(
            contentPadding:EdgeInsets.zero,
            value:serviceDay,
            title:Text(_hi?'इस तारीख पर सेवा उपलब्ध होगी':'Service is available on this date'),
            onChanged:(v)=>setDialog(()=>serviceDay=v??false),
          ),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(_hi?'रद्द':'Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(_hi?'Save':'Save')),
        ],
      ),
    ));
    if(confirmed!=true)return;
    if(name.text.trim().isEmpty){_message(_hi?'Holiday का नाम भरें।':'Enter a holiday name.');return;}
    await _save(() async {
      await _api.postAuthenticatedJson('/v1/billing/holidays',{
        'date':date.text.trim(),'name':name.text.trim(),'reason':reason.text.trim(),
        'holidayType':type,
        'applicableBookingTypes':scope=='both'?['monthly','temporary']:[scope],
        'isServiceDay':serviceDay,
      });
    });
  }

  Future<void> _changeStatus(String path,String id,String status) async {
    await _save(()async{
      await _api.postAuthenticatedJson('$path/${Uri.encodeComponent(id)}',{'status':status});
    });
  }

  Future<void> _changeHolidayStatus(Map<String,dynamic> holiday,bool active) async {
    await _save(()async{
      await _api.postAuthenticatedJson('/v1/billing/holidays/${Uri.encodeComponent(holiday['id'].toString())}',{'active':active});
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
            _metric(_hi?'Refunded':'Refunded',_summary['refundedAmount']),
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
      const SizedBox(height:8),
      FilledButton.icon(onPressed:_saving?null:_createBill,icon:const Icon(Icons.add_card),label:Text(_hi?'नया Bill बनाएं':'Generate new bill')),
      for(final bill in _bills)
        Card(child:ListTile(
          title:Text('${bill['invoiceNumber']} • ${_money(bill['finalAmount'])}'),
          subtitle:Text('${bill['customerName']??bill['customerId']} • ${bill['billingStatus']} / ${bill['paymentStatus']}\nDue: ${_money(bill['outstandingAmount'])} • ${_date(bill['invoiceDate'])}'),
          isThreeLine:true,
          onTap:()=>_showInvoice(bill),
          trailing:PopupMenuButton<String>(
            onSelected:(value){if(value=='invoice')_showInvoice(bill);if(value=='payment')_recordPayment(bill);if(value=='due_date')_changeDueDate(bill);if(value=='adjustment')_recordAdjustment(bill);if(value=='cancel')_cancelBill(bill);},
            itemBuilder:(_)=>[
              PopupMenuItem(value:'invoice',child:Text(_hi?'Invoice देखें':'View invoice')),
              PopupMenuItem(value:'payment',child:Text(_hi?'Payment जोड़ें':'Record payment')),
              PopupMenuItem(value:'due_date',child:Text(_hi?'Due Date बदलें':'Change due date')),
              PopupMenuItem(value:'adjustment',child:Text(_hi?'Adjustment / Refund':'Adjustment / refund')),
              PopupMenuItem(value:'cancel',child:Text(_hi?'Bill Cancel करें':'Cancel bill')),
            ],
          ),
        )),
      if(_bills.isEmpty)Padding(padding:const EdgeInsets.all(16),child:Text(_hi?'अभी कोई Bill नहीं है।':'No bills found.')),
    ]));
  }

  Widget _cycles(){
    return RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.all(16),children:[
      Text(_hi?'Membership Renewal & Billing Cycle':'Membership renewal & billing cycle',style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold)),
      for(final profile in _profiles)
        Card(child:ListTile(
          title:Text(_customerName(profile['customerId'].toString())),
          subtitle:Text('Joining: ${_date(profile['joiningDate'])} • Next: ${_date(profile['nextBillingDate'])}\nDue: ${_date(profile['dueDate'])} • ${profile['billingCycle']}'),
          isThreeLine:true,
          trailing:IconButton(icon:const Icon(Icons.edit_calendar_outlined,color:_orange),onPressed:()=>_editBillingProfile(profile)),
        )),
      if(_profiles.isEmpty)Padding(padding:const EdgeInsets.all(16),child:Text(_hi?'अभी कोई Billing Profile नहीं है।':'No billing profiles found.')),
    ]));
  }

  Widget _rules(){
    return ListView(padding:const EdgeInsets.all(16),children:[
      FilledButton.icon(onPressed:_saving?null:_createDiscount,icon:const Icon(Icons.percent),label:Text(_hi?'Discount Rate जोड़ें':'Add discount rate')),
      for(final item in _discounts)
        Card(child:ListTile(
          title:Text(_discountLabel(item['config']?['discountType'],item['config']?['discountValue'])),
          subtitle:Text('${item['status']} • ${_date(item['effectiveAt'])}'),
          trailing:PopupMenuButton<String>(
            onSelected:(value)=>_changeStatus('/v1/billing/discounts',item['id'].toString(),value),
            itemBuilder:(_)=>[
              const PopupMenuItem(value:'active',child:Text('Activate')),
              const PopupMenuItem(value:'inactive',child:Text('Deactivate')),
            ],
          ),
        )),
      const Divider(height:28),
      FilledButton.icon(onPressed:_saving?null:_createCoupon,icon:const Icon(Icons.local_offer_outlined),label:Text(_hi?'Coupon जोड़ें':'Add coupon')),
      for(final item in _coupons)
        Card(child:ListTile(
          title:Text(item['code'].toString()),
          subtitle:Text('${_discountLabel(item['discountType'],item['discountValue'])} • ${item['status']}'),
          trailing:PopupMenuButton<String>(
            onSelected:(value)=>_changeStatus('/v1/billing/coupons',item['id'].toString(),value),
            itemBuilder:(_)=>[
              const PopupMenuItem(value:'active',child:Text('Activate')),
              const PopupMenuItem(value:'inactive',child:Text('Deactivate')),
            ],
          ),
        )),
      const Divider(height:28),
      FilledButton.icon(onPressed:_saving?null:_createHoliday,icon:const Icon(Icons.event_busy_outlined),label:Text(_hi?'Temporary Holiday जोड़ें':'Add temporary holiday')),
      for(final item in _holidays)
        Card(child:ListTile(
          title:Text('${item['name']}'),
          subtitle:Text('${_date(item['date'])} • ${item['holidayType']} • ${item['active']==true?'Active':'Inactive'}'),
          trailing:PopupMenuButton<String>(
            onSelected:(value)=>_changeHolidayStatus(item,value=='active'),
            itemBuilder:(_)=>[
              const PopupMenuItem(value:'active',child:Text('Activate')),
              const PopupMenuItem(value:'inactive',child:Text('Deactivate')),
            ],
          ),
        )),
    ]);
  }

  @override
  Widget build(BuildContext context){
    return DefaultTabController(
      length:5,
      initialIndex: widget.initialTab.clamp(0, 4).toInt(),
      child:Scaffold(
        appBar:AppBar(
          title:Text(_hi?'Billing & Pricing':'Billing & Pricing'),
          bottom:TabBar(isScrollable:true,tabs:[
            Tab(text:_hi?'Overview':'Overview'),
            Tab(text:_hi?'Plans':'Plans'),
            Tab(text:_hi?'Bills':'Bills'),
            Tab(text:_hi?'Cycles':'Cycles'),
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
                TabBarView(children:[_overview(),_pricing(),_bills(),_cycles(),_rules()]),
                if(_saving)const Align(alignment:Alignment.topCenter,child:LinearProgressIndicator(color:_orange)),
              ]),
      ),
    );
  }
}
