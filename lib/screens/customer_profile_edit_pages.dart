import 'package:flutter/material.dart';
import '../data/app_data.dart';

Future<bool> _confirmChange(BuildContext context, String title, String before, String after, bool hi) async {
  return await showDialog<bool>(context: context, barrierDismissible: false, builder: (ctx) => AlertDialog(
    title: Text(title),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(hi ? 'पुरानी जानकारी' : 'Current value', style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(before.isEmpty ? '-' : before),
      const SizedBox(height: 12),
      Text(hi ? 'नई जानकारी' : 'New value', style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(after.isEmpty ? '-' : after),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(hi ? 'रद्द करें' : 'Cancel')),
      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(hi ? 'पुष्टि करें और सेव करें' : 'Confirm & Save')),
    ],
  )) ?? false;
}

Future<void> _saveCustomer(BuildContext context, AppData data, WalkCustomer customer) async {
  try {
    await data.saveCustomer(customer);
    if (context.mounted) Navigator.pop(context);
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save to Cloud: $e')));
  }
}

class EditCustomerNamePage extends StatefulWidget {
  const EditCustomerNamePage({super.key, required this.data, required this.customer});
  final AppData data; final WalkCustomer customer;
  @override State<EditCustomerNamePage> createState() => _EditCustomerNamePageState();
}
class _EditCustomerNamePageState extends State<EditCustomerNamePage> {
  late final TextEditingController value = TextEditingController(text: widget.customer.name);
  @override void dispose() { value.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'नाम बदलें' : 'Edit name')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: value, autofocus: true, decoration: InputDecoration(labelText: hi ? 'ग्राहक का नाम' : 'Customer name')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          final next = value.text.trim(); if (next.isEmpty) return;
          if (!await _confirmChange(context, hi ? 'नाम की पुष्टि करें' : 'Confirm name', widget.customer.name, next, hi)) return;
          await _saveCustomer(context, widget.data, widget.customer.copyWith(name: next));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class ChangeCustomerPhonePage extends StatefulWidget {
  const ChangeCustomerPhonePage({super.key, required this.data, required this.customer});
  final AppData data; final WalkCustomer customer;
  @override State<ChangeCustomerPhonePage> createState() => _ChangeCustomerPhonePageState();
}
class _ChangeCustomerPhonePageState extends State<ChangeCustomerPhonePage> {
  final first = TextEditingController(); final second = TextEditingController();
  @override void dispose() { first.dispose(); second.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'मोबाइल नंबर बदलें' : 'Change mobile number')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(hi ? 'पुराना नंबर: ${widget.customer.phone}' : 'Current number: ${widget.customer.phone}'),
        const SizedBox(height: 12),
        TextField(controller: first, keyboardType: TextInputType.phone, maxLength: 10, decoration: InputDecoration(labelText: hi ? 'नया मोबाइल नंबर' : 'New mobile number')),
        TextField(controller: second, keyboardType: TextInputType.phone, maxLength: 10, decoration: InputDecoration(labelText: hi ? 'नया नंबर दोबारा लिखें' : 'Re-enter new number')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          final a = first.text.trim(), b = second.text.trim();
          if (!RegExp(r'^\d{10}$').hasMatch(a) || a != b || a == widget.customer.phone) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'दोनों जगह एक जैसा नया 10 अंकों का नंबर लिखें।' : 'Enter the same new 10-digit number twice.'))); return;
          }
          if (!await _confirmChange(context, hi ? 'मोबाइल नंबर की पुष्टि करें' : 'Confirm mobile number', widget.customer.phone, a, hi)) return;
          await _saveCustomer(context, widget.data, widget.customer.copyWith(phone: a));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class EditCustomerAddressPage extends StatefulWidget {
  const EditCustomerAddressPage({super.key, required this.data, required this.customer});
  final AppData data;
  final WalkCustomer customer;
  @override
  State<EditCustomerAddressPage> createState() => _EditCustomerAddressPageState();
}

class _EditCustomerAddressPageState extends State<EditCustomerAddressPage> {
  late final flat = TextEditingController(text: widget.customer.addressFlat);
  late final society = TextEditingController(
    text: widget.customer.addressSociety.isEmpty ? widget.customer.address : widget.customer.addressSociety,
  );
  late final city = TextEditingController(
    text: widget.customer.addressCity.isEmpty ? 'Greater Noida West' : widget.customer.addressCity,
  );
  late final pin = TextEditingController(text: widget.customer.addressPin);
  String? area;

  @override
  void initState() {
    super.initState();
    area = widget.customer.addressArea.isEmpty ? null : widget.customer.addressArea;
  }

  @override
  void dispose() {
    flat.dispose();
    society.dispose();
    city.dispose();
    pin.dispose();
    super.dispose();
  }

  String get formatted => [
    flat.text.trim(), society.text.trim(), area ?? '', city.text.trim(), pin.text.trim(),
  ].where((value) => value.isNotEmpty).join(', ');

  @override
  Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(
      appBar: AppBar(title: Text(hi ? 'पता बदलें' : 'Edit address')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: flat, decoration: InputDecoration(
          labelText: hi ? 'फ्लैट / मकान नंबर' : 'Flat / House Number',
        )),
        const SizedBox(height: 12),
        TextField(controller: society, decoration: InputDecoration(
          labelText: hi ? 'सोसाइटी का नाम' : 'Society Name',
        )),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: area,
          hint: Text(hi ? 'एरिया चुनें' : 'Select area'),
          decoration: InputDecoration(labelText: hi ? 'एरिया' : 'Area'),
          items: const [
            DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')),
            DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2')),
          ],
          onChanged: (value) => setState(() => area = value),
        ),
        const SizedBox(height: 12),
        TextField(controller: city, decoration: InputDecoration(
          labelText: hi ? 'शहर / लोकेशन' : 'City / Location',
        )),
        const SizedBox(height: 12),
        TextField(controller: pin, keyboardType: TextInputType.number, maxLength: 6,
          decoration: InputDecoration(
            labelText: hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)',
            helperText: hi ? 'सत्यापित ऑटो-मैपिंग उपलब्ध नहीं है।' : 'No verified automatic PIN mapping is configured.',
          )),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () async {
            if (flat.text.trim().isEmpty || society.text.trim().isEmpty || area == null || city.text.trim().isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(hi ? 'फ्लैट, सोसाइटी, एरिया और शहर भरें।' : 'Enter flat, society, area and city.'),
              ));
              return;
            }
            if (pin.text.trim().isNotEmpty && !RegExp(r'^\d{6}$').hasMatch(pin.text.trim())) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(hi ? 'पिन कोड 6 अंकों का होना चाहिए।' : 'PIN Code must contain 6 digits.'),
              ));
              return;
            }
            final next = formatted;
            if (!await _confirmChange(context, hi ? 'पते की पुष्टि करें' : 'Confirm address', widget.customer.address, next, hi)) return;
            await _saveCustomer(context, widget.data, widget.customer.copyWith(
              address: next,
              addressFlat: flat.text.trim(),
              addressSociety: society.text.trim(),
              addressArea: area ?? '',
              addressCity: city.text.trim(),
              addressPin: pin.text.trim(),
            ));
          },
          child: Text(hi ? 'आगे बढ़ें' : 'Continue'),
        ),
      ]),
    );
  }
}

class EditCustomerPetPage extends StatefulWidget {
  const EditCustomerPetPage({super.key, required this.data, required this.customer, required this.pet});
  final AppData data; final WalkCustomer customer; final CustomerPet pet;
  @override State<EditCustomerPetPage> createState() => _EditCustomerPetPageState();
}
class _EditCustomerPetPageState extends State<EditCustomerPetPage> {
  late final name = TextEditingController(text: widget.pet.name);
  late final breed = TextEditingController(text: widget.pet.breed);
  late final age = TextEditingController(text: widget.pet.age.toString());
  late final notes = TextEditingController(text: widget.pet.notes);
  @override void dispose() { name.dispose(); breed.dispose(); age.dispose(); notes.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'पेट एडिट करें' : 'Edit pet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: hi ? 'पेट का नाम' : 'Pet name')),
        TextField(controller: breed, decoration: InputDecoration(labelText: hi ? 'नस्ल' : 'Breed')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hi ? 'उम्र' : 'Age')),
        TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: hi ? 'नोट्स' : 'Notes')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          final changed = CustomerPet(id: widget.pet.id, name: name.text.trim(), breed: breed.text.trim(), age: int.tryParse(age.text.trim()) ?? 0, notes: notes.text.trim());
          final before = '${widget.pet.name} • ${widget.pet.breed} • ${widget.pet.age} • ${widget.pet.notes}';
          final after = '${changed.name} • ${changed.breed} • ${changed.age} • ${changed.notes}';
          if (!await _confirmChange(context, hi ? 'पेट की जानकारी की पुष्टि करें' : 'Confirm pet details', before, after, hi)) return;
          final pets = widget.customer.customerPets.map((p) => p.id == changed.id ? changed : p).toList();
          await _saveCustomer(context, widget.data, widget.customer.copyWith(pets: pets, petName: pets.first.name, breed: pets.first.breed, age: pets.first.age, notes: pets.first.notes));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class AddCustomerPetPage extends StatefulWidget {
  const AddCustomerPetPage({super.key, required this.data, required this.customer});
  final AppData data; final WalkCustomer customer;
  @override State<AddCustomerPetPage> createState() => _AddCustomerPetPageState();
}
class _AddCustomerPetPageState extends State<AddCustomerPetPage> {
  final name = TextEditingController(); final breed = TextEditingController(); final age = TextEditingController(text: '0'); final notes = TextEditingController();
  @override void dispose() { name.dispose(); breed.dispose(); age.dispose(); notes.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'नया पेट जोड़ें' : 'Add pet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: hi ? 'पेट का नाम' : 'Pet name')),
        TextField(controller: breed, decoration: InputDecoration(labelText: hi ? 'नस्ल' : 'Breed')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hi ? 'उम्र' : 'Age')),
        TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: hi ? 'नोट्स' : 'Notes')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          final pet = CustomerPet(id: 'pet-${DateTime.now().microsecondsSinceEpoch}', name: name.text.trim(), breed: breed.text.trim(), age: int.tryParse(age.text.trim()) ?? 0, notes: notes.text.trim());
          if (!await _confirmChange(context, hi ? 'नया पेट जोड़ने की पुष्टि करें' : 'Confirm new pet', '-', '${pet.name} • ${pet.breed}', hi)) return;
          final pets = [...widget.customer.customerPets, pet];
          await _saveCustomer(context, widget.data, widget.customer.copyWith(pets: pets, petName: pets.first.name, breed: pets.first.breed, age: pets.first.age, notes: pets.first.notes));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

Future<void> removeCustomerPet(BuildContext context, AppData data, WalkCustomer customer, CustomerPet pet, bool hi) async {
  final pets = customer.customerPets;
  if (pets.length <= 1) return;
  if (!await _confirmChange(context, hi ? 'पेट हटाने की पुष्टि करें' : 'Confirm remove pet', pet.name, hi ? 'हट जाएगा' : 'Will be removed', hi)) return;
  final next = pets.where((p) => p.id != pet.id).toList();
  await data.saveCustomer(customer.copyWith(pets: next, petName: next.first.name, breed: next.first.breed, age: next.first.age, notes: next.first.notes));
}
).hasMatch(a) || a != b || a == widget.customer.phone) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'दोनों जगह एक जैसा नया 10 अंकों का नंबर लिखें।' : 'Enter the same new 10-digit number twice.'))); return;
          }
          if (!await _confirmChange(context, hi ? 'मोबाइल नंबर की पुष्टि करें' : 'Confirm mobile number', widget.customer.phone, a, hi)) return;
          await _saveCustomer(context, widget.data, widget.customer.copyWith(phone: a));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class EditCustomerAddressPage extends StatefulWidget {
  const EditCustomerAddressPage({super.key, required this.data, required this.customer});
  final AppData data; final WalkCustomer customer;
  @override State<EditCustomerAddressPage> createState() => _EditCustomerAddressPageState();
}
class _EditCustomerAddressPageState extends State<EditCustomerAddressPage> {
  late final flat = TextEditingController(text: widget.customer.addressFlat);
  late final society = TextEditingController(text: widget.customer.addressSociety.isEmpty ? widget.customer.address : widget.customer.addressSociety);
  late final city = TextEditingController(text: widget.customer.addressCity.isEmpty ? 'Greater Noida West' : widget.customer.addressCity);
  late final pin = TextEditingController(text: widget.customer.addressPin);
  late String area = widget.customer.addressArea.isEmpty ? 'Gaur City 1' : widget.customer.addressArea;
  @override void dispose() { flat.dispose(); society.dispose(); city.dispose(); pin.dispose(); super.dispose(); }
  String get formatted => [flat.text.trim(), society.text.trim(), area, city.text.trim(), pin.text.trim()].where((v) => v.isNotEmpty).join(', ');
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'पता बदलें' : 'Edit address')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: flat, decoration: InputDecoration(labelText: hi ? 'फ्लैट / मकान नंबर' : 'Flat / House Number')),
        const SizedBox(height: 12),
        TextField(controller: society, decoration: InputDecoration(labelText: hi ? 'सोसाइटी का नाम' : 'Society Name')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: area, decoration: InputDecoration(labelText: hi ? 'एरिया' : 'Area'),
          items: const [DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')), DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2'))],
          onChanged: (v) => setState(() => area = v ?? area)),
        const SizedBox(height: 12),
        TextField(controller: city, decoration: InputDecoration(labelText: hi ? 'शहर / लोकेशन' : 'City / Location')),
        const SizedBox(height: 12),
        TextField(controller: pin, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(labelText: hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', helperText: hi ? 'सत्यापित ऑटो-मैपिंग उपलब्ध नहीं है।' : 'No verified automatic PIN mapping is configured.')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          final next = formatted; if (flat.text.trim().isEmpty || society.text.trim().isEmpty || city.text.trim().isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'फ्लैट, सोसाइटी और शहर भरें।' : 'Enter flat, society and city.'))); return;
          }
          if (!await _confirmChange(context, hi ? 'पते की पुष्टि करें' : 'Confirm address', widget.customer.address, next, hi)) return;
          await _saveCustomer(context, widget.data, widget.customer.copyWith(address: next, addressFlat: flat.text.trim(), addressSociety: society.text.trim(), addressArea: area, addressCity: city.text.trim(), addressPin: pin.text.trim()));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class EditCustomerPetPage extends StatefulWidget {
  const EditCustomerPetPage({super.key, required this.data, required this.customer, required this.pet});
  final AppData data; final WalkCustomer customer; final CustomerPet pet;
  @override State<EditCustomerPetPage> createState() => _EditCustomerPetPageState();
}
class _EditCustomerPetPageState extends State<EditCustomerPetPage> {
  late final name = TextEditingController(text: widget.pet.name);
  late final breed = TextEditingController(text: widget.pet.breed);
  late final age = TextEditingController(text: widget.pet.age.toString());
  late final notes = TextEditingController(text: widget.pet.notes);
  @override void dispose() { name.dispose(); breed.dispose(); age.dispose(); notes.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'पेट एडिट करें' : 'Edit pet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: hi ? 'पेट का नाम' : 'Pet name')),
        TextField(controller: breed, decoration: InputDecoration(labelText: hi ? 'नस्ल' : 'Breed')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hi ? 'उम्र' : 'Age')),
        TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: hi ? 'नोट्स' : 'Notes')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          final changed = CustomerPet(id: widget.pet.id, name: name.text.trim(), breed: breed.text.trim(), age: int.tryParse(age.text.trim()) ?? 0, notes: notes.text.trim());
          final before = '${widget.pet.name} • ${widget.pet.breed} • ${widget.pet.age} • ${widget.pet.notes}';
          final after = '${changed.name} • ${changed.breed} • ${changed.age} • ${changed.notes}';
          if (!await _confirmChange(context, hi ? 'पेट की जानकारी की पुष्टि करें' : 'Confirm pet details', before, after, hi)) return;
          final pets = widget.customer.customerPets.map((p) => p.id == changed.id ? changed : p).toList();
          await _saveCustomer(context, widget.data, widget.customer.copyWith(pets: pets, petName: pets.first.name, breed: pets.first.breed, age: pets.first.age, notes: pets.first.notes));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class AddCustomerPetPage extends StatefulWidget {
  const AddCustomerPetPage({super.key, required this.data, required this.customer});
  final AppData data; final WalkCustomer customer;
  @override State<AddCustomerPetPage> createState() => _AddCustomerPetPageState();
}
class _AddCustomerPetPageState extends State<AddCustomerPetPage> {
  final name = TextEditingController(); final breed = TextEditingController(); final age = TextEditingController(text: '0'); final notes = TextEditingController();
  @override void dispose() { name.dispose(); breed.dispose(); age.dispose(); notes.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'नया पेट जोड़ें' : 'Add pet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: hi ? 'पेट का नाम' : 'Pet name')),
        TextField(controller: breed, decoration: InputDecoration(labelText: hi ? 'नस्ल' : 'Breed')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hi ? 'उम्र' : 'Age')),
        TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: hi ? 'नोट्स' : 'Notes')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          final pet = CustomerPet(id: 'pet-${DateTime.now().microsecondsSinceEpoch}', name: name.text.trim(), breed: breed.text.trim(), age: int.tryParse(age.text.trim()) ?? 0, notes: notes.text.trim());
          if (!await _confirmChange(context, hi ? 'नया पेट जोड़ने की पुष्टि करें' : 'Confirm new pet', '-', '${pet.name} • ${pet.breed}', hi)) return;
          final pets = [...widget.customer.customerPets, pet];
          await _saveCustomer(context, widget.data, widget.customer.copyWith(pets: pets, petName: pets.first.name, breed: pets.first.breed, age: pets.first.age, notes: pets.first.notes));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

Future<void> removeCustomerPet(BuildContext context, AppData data, WalkCustomer customer, CustomerPet pet, bool hi) async {
  final pets = customer.customerPets;
  if (pets.length <= 1) return;
  if (!await _confirmChange(context, hi ? 'पेट हटाने की पुष्टि करें' : 'Confirm remove pet', pet.name, hi ? 'हट जाएगा' : 'Will be removed', hi)) return;
  final next = pets.where((p) => p.id != pet.id).toList();
  await data.saveCustomer(customer.copyWith(pets: next, petName: next.first.name, breed: next.first.breed, age: next.first.age, notes: next.first.notes));
}
).hasMatch(pin.text.trim())) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'पिन कोड 6 अंकों का होना चाहिए।' : 'PIN Code must contain 6 digits.'))); return; }
          if (!await _confirmChange(context, hi ? 'पते की पुष्टि करें' : 'Confirm address', widget.customer.address, next, hi)) return;
          await _saveCustomer(context, widget.data, widget.customer.copyWith(address: next, addressFlat: flat.text.trim(), addressSociety: society.text.trim(), addressArea: area ?? '', addressCity: city.text.trim(), addressPin: pin.text.trim()));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class EditCustomerPetPage) return;
          await _saveCustomer(context, widget.data, widget.customer.copyWith(address: next, addressFlat: flat.text.trim(), addressSociety: society.text.trim(), addressArea: area, addressCity: city.text.trim(), addressPin: pin.text.trim()));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class EditCustomerPetPage extends StatefulWidget {
  const EditCustomerPetPage({super.key, required this.data, required this.customer, required this.pet});
  final AppData data; final WalkCustomer customer; final CustomerPet pet;
  @override State<EditCustomerPetPage> createState() => _EditCustomerPetPageState();
}
class _EditCustomerPetPageState extends State<EditCustomerPetPage> {
  late final name = TextEditingController(text: widget.pet.name);
  late final breed = TextEditingController(text: widget.pet.breed);
  late final age = TextEditingController(text: widget.pet.age.toString());
  late final notes = TextEditingController(text: widget.pet.notes);
  @override void dispose() { name.dispose(); breed.dispose(); age.dispose(); notes.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'पेट एडिट करें' : 'Edit pet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: hi ? 'पेट का नाम' : 'Pet name')),
        TextField(controller: breed, decoration: InputDecoration(labelText: hi ? 'नस्ल' : 'Breed')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hi ? 'उम्र' : 'Age')),
        TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: hi ? 'नोट्स' : 'Notes')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          final changed = CustomerPet(id: widget.pet.id, name: name.text.trim(), breed: breed.text.trim(), age: int.tryParse(age.text.trim()) ?? 0, notes: notes.text.trim());
          final before = '${widget.pet.name} • ${widget.pet.breed} • ${widget.pet.age} • ${widget.pet.notes}';
          final after = '${changed.name} • ${changed.breed} • ${changed.age} • ${changed.notes}';
          if (!await _confirmChange(context, hi ? 'पेट की जानकारी की पुष्टि करें' : 'Confirm pet details', before, after, hi)) return;
          final pets = widget.customer.customerPets.map((p) => p.id == changed.id ? changed : p).toList();
          await _saveCustomer(context, widget.data, widget.customer.copyWith(pets: pets, petName: pets.first.name, breed: pets.first.breed, age: pets.first.age, notes: pets.first.notes));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class AddCustomerPetPage extends StatefulWidget {
  const AddCustomerPetPage({super.key, required this.data, required this.customer});
  final AppData data; final WalkCustomer customer;
  @override State<AddCustomerPetPage> createState() => _AddCustomerPetPageState();
}
class _AddCustomerPetPageState extends State<AddCustomerPetPage> {
  final name = TextEditingController(); final breed = TextEditingController(); final age = TextEditingController(text: '0'); final notes = TextEditingController();
  @override void dispose() { name.dispose(); breed.dispose(); age.dispose(); notes.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'नया पेट जोड़ें' : 'Add pet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: hi ? 'पेट का नाम' : 'Pet name')),
        TextField(controller: breed, decoration: InputDecoration(labelText: hi ? 'नस्ल' : 'Breed')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hi ? 'उम्र' : 'Age')),
        TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: hi ? 'नोट्स' : 'Notes')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          final pet = CustomerPet(id: 'pet-${DateTime.now().microsecondsSinceEpoch}', name: name.text.trim(), breed: breed.text.trim(), age: int.tryParse(age.text.trim()) ?? 0, notes: notes.text.trim());
          if (!await _confirmChange(context, hi ? 'नया पेट जोड़ने की पुष्टि करें' : 'Confirm new pet', '-', '${pet.name} • ${pet.breed}', hi)) return;
          final pets = [...widget.customer.customerPets, pet];
          await _saveCustomer(context, widget.data, widget.customer.copyWith(pets: pets, petName: pets.first.name, breed: pets.first.breed, age: pets.first.age, notes: pets.first.notes));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

Future<void> removeCustomerPet(BuildContext context, AppData data, WalkCustomer customer, CustomerPet pet, bool hi) async {
  final pets = customer.customerPets;
  if (pets.length <= 1) return;
  if (!await _confirmChange(context, hi ? 'पेट हटाने की पुष्टि करें' : 'Confirm remove pet', pet.name, hi ? 'हट जाएगा' : 'Will be removed', hi)) return;
  final next = pets.where((p) => p.id != pet.id).toList();
  await data.saveCustomer(customer.copyWith(pets: next, petName: next.first.name, breed: next.first.breed, age: next.first.age, notes: next.first.notes));
}
).hasMatch(a) || a != b || a == widget.customer.phone) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'दोनों जगह एक जैसा नया 10 अंकों का नंबर लिखें।' : 'Enter the same new 10-digit number twice.'))); return;
          }
          if (!await _confirmChange(context, hi ? 'मोबाइल नंबर की पुष्टि करें' : 'Confirm mobile number', widget.customer.phone, a, hi)) return;
          await _saveCustomer(context, widget.data, widget.customer.copyWith(phone: a));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class EditCustomerAddressPage extends StatefulWidget {
  const EditCustomerAddressPage({super.key, required this.data, required this.customer});
  final AppData data; final WalkCustomer customer;
  @override State<EditCustomerAddressPage> createState() => _EditCustomerAddressPageState();
}
class _EditCustomerAddressPageState extends State<EditCustomerAddressPage> {
  late final flat = TextEditingController(text: widget.customer.addressFlat);
  late final society = TextEditingController(text: widget.customer.addressSociety.isEmpty ? widget.customer.address : widget.customer.addressSociety);
  late final city = TextEditingController(text: widget.customer.addressCity.isEmpty ? 'Greater Noida West' : widget.customer.addressCity);
  late final pin = TextEditingController(text: widget.customer.addressPin);
  late String area = widget.customer.addressArea.isEmpty ? 'Gaur City 1' : widget.customer.addressArea;
  @override void dispose() { flat.dispose(); society.dispose(); city.dispose(); pin.dispose(); super.dispose(); }
  String get formatted => [flat.text.trim(), society.text.trim(), area, city.text.trim(), pin.text.trim()].where((v) => v.isNotEmpty).join(', ');
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'पता बदलें' : 'Edit address')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: flat, decoration: InputDecoration(labelText: hi ? 'फ्लैट / मकान नंबर' : 'Flat / House Number')),
        const SizedBox(height: 12),
        TextField(controller: society, decoration: InputDecoration(labelText: hi ? 'सोसाइटी का नाम' : 'Society Name')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(value: area, decoration: InputDecoration(labelText: hi ? 'एरिया' : 'Area'),
          items: const [DropdownMenuItem(value: 'Gaur City 1', child: Text('Gaur City 1')), DropdownMenuItem(value: 'Gaur City 2', child: Text('Gaur City 2'))],
          onChanged: (v) => setState(() => area = v ?? area)),
        const SizedBox(height: 12),
        TextField(controller: city, decoration: InputDecoration(labelText: hi ? 'शहर / लोकेशन' : 'City / Location')),
        const SizedBox(height: 12),
        TextField(controller: pin, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(labelText: hi ? 'पिन कोड (मैन्युअल)' : 'PIN Code (manual)', helperText: hi ? 'सत्यापित ऑटो-मैपिंग उपलब्ध नहीं है।' : 'No verified automatic PIN mapping is configured.')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          final next = formatted; if (flat.text.trim().isEmpty || society.text.trim().isEmpty || city.text.trim().isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(hi ? 'फ्लैट, सोसाइटी और शहर भरें।' : 'Enter flat, society and city.'))); return;
          }
          if (!await _confirmChange(context, hi ? 'पते की पुष्टि करें' : 'Confirm address', widget.customer.address, next, hi)) return;
          await _saveCustomer(context, widget.data, widget.customer.copyWith(address: next, addressFlat: flat.text.trim(), addressSociety: society.text.trim(), addressArea: area, addressCity: city.text.trim(), addressPin: pin.text.trim()));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class EditCustomerPetPage extends StatefulWidget {
  const EditCustomerPetPage({super.key, required this.data, required this.customer, required this.pet});
  final AppData data; final WalkCustomer customer; final CustomerPet pet;
  @override State<EditCustomerPetPage> createState() => _EditCustomerPetPageState();
}
class _EditCustomerPetPageState extends State<EditCustomerPetPage> {
  late final name = TextEditingController(text: widget.pet.name);
  late final breed = TextEditingController(text: widget.pet.breed);
  late final age = TextEditingController(text: widget.pet.age.toString());
  late final notes = TextEditingController(text: widget.pet.notes);
  @override void dispose() { name.dispose(); breed.dispose(); age.dispose(); notes.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'पेट एडिट करें' : 'Edit pet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: hi ? 'पेट का नाम' : 'Pet name')),
        TextField(controller: breed, decoration: InputDecoration(labelText: hi ? 'नस्ल' : 'Breed')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hi ? 'उम्र' : 'Age')),
        TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: hi ? 'नोट्स' : 'Notes')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          final changed = CustomerPet(id: widget.pet.id, name: name.text.trim(), breed: breed.text.trim(), age: int.tryParse(age.text.trim()) ?? 0, notes: notes.text.trim());
          final before = '${widget.pet.name} • ${widget.pet.breed} • ${widget.pet.age} • ${widget.pet.notes}';
          final after = '${changed.name} • ${changed.breed} • ${changed.age} • ${changed.notes}';
          if (!await _confirmChange(context, hi ? 'पेट की जानकारी की पुष्टि करें' : 'Confirm pet details', before, after, hi)) return;
          final pets = widget.customer.customerPets.map((p) => p.id == changed.id ? changed : p).toList();
          await _saveCustomer(context, widget.data, widget.customer.copyWith(pets: pets, petName: pets.first.name, breed: pets.first.breed, age: pets.first.age, notes: pets.first.notes));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

class AddCustomerPetPage extends StatefulWidget {
  const AddCustomerPetPage({super.key, required this.data, required this.customer});
  final AppData data; final WalkCustomer customer;
  @override State<AddCustomerPetPage> createState() => _AddCustomerPetPageState();
}
class _AddCustomerPetPageState extends State<AddCustomerPetPage> {
  final name = TextEditingController(); final breed = TextEditingController(); final age = TextEditingController(text: '0'); final notes = TextEditingController();
  @override void dispose() { name.dispose(); breed.dispose(); age.dispose(); notes.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) {
    final hi = Localizations.localeOf(context).languageCode == 'hi';
    return Scaffold(appBar: AppBar(title: Text(hi ? 'नया पेट जोड़ें' : 'Add pet')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: name, decoration: InputDecoration(labelText: hi ? 'पेट का नाम' : 'Pet name')),
        TextField(controller: breed, decoration: InputDecoration(labelText: hi ? 'नस्ल' : 'Breed')),
        TextField(controller: age, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: hi ? 'उम्र' : 'Age')),
        TextField(controller: notes, maxLines: 3, decoration: InputDecoration(labelText: hi ? 'नोट्स' : 'Notes')),
        const SizedBox(height: 18),
        FilledButton(onPressed: () async {
          if (name.text.trim().isEmpty) return;
          final pet = CustomerPet(id: 'pet-${DateTime.now().microsecondsSinceEpoch}', name: name.text.trim(), breed: breed.text.trim(), age: int.tryParse(age.text.trim()) ?? 0, notes: notes.text.trim());
          if (!await _confirmChange(context, hi ? 'नया पेट जोड़ने की पुष्टि करें' : 'Confirm new pet', '-', '${pet.name} • ${pet.breed}', hi)) return;
          final pets = [...widget.customer.customerPets, pet];
          await _saveCustomer(context, widget.data, widget.customer.copyWith(pets: pets, petName: pets.first.name, breed: pets.first.breed, age: pets.first.age, notes: pets.first.notes));
        }, child: Text(hi ? 'आगे बढ़ें' : 'Continue')),
      ]));
  }
}

Future<void> removeCustomerPet(BuildContext context, AppData data, WalkCustomer customer, CustomerPet pet, bool hi) async {
  final pets = customer.customerPets;
  if (pets.length <= 1) return;
  if (!await _confirmChange(context, hi ? 'पेट हटाने की पुष्टि करें' : 'Confirm remove pet', pet.name, hi ? 'हट जाएगा' : 'Will be removed', hi)) return;
  final next = pets.where((p) => p.id != pet.id).toList();
  await data.saveCustomer(customer.copyWith(pets: next, petName: next.first.name, breed: next.first.breed, age: next.first.age, notes: next.first.notes));
}
