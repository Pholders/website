/// Server answers for mobile_layout_test: enough real-looking data that each
/// page draws its rows, cards and badges, not just its empty state. Names and
/// amounts run long on purpose: a row that fits "Ann Lee" can still break on
/// "Nomvula Mthembu-Khumalo".
library;

/// The answer to [method] [path], or null for an empty success.
Map<String, Object?>? fixtureFor(String method, String path) {
  // The legacy client asks for 'orders/1' under the /api base; the newer one
  // for '/users/...'. Compare without either prefix.
  var p = path.startsWith('/') ? path : '/$path';
  if (p.startsWith('/api/')) p = p.substring(4);
  if (method != 'GET') return ok({});

  for (final (pattern, answer) in _routes) {
    if (RegExp('^$pattern\$').hasMatch(p)) return ok(answer());
  }
  return null;
}

Map<String, Object?> ok(Object? data) => {'success': true, 'data': data};

String _day(int offset, [int hour = 0]) {
  final now = DateTime.now();
  return DateTime.utc(now.year, now.month, now.day + offset, hour)
      .toIso8601String();
}

const _names = [
  'Nomvula Mthembu-Khumalo',
  'Sipho Dlamini',
  'Ayanda Zulu',
  'Lerato Molefe',
  'Johannes van der Merwe',
  'Thandiwe Nkosi',
];

final List<(String, Object? Function())> _routes = [
  // ─── Doctor ────────────────────────────────────────────────────────────────
  (
    r'/users/doctor/appointments',
    () => {
          'appointments': [
            for (var i = 0; i < 10; i++)
              {
                'id': 100 + i,
                'patientId': 20 + i % _names.length,
                'patientName': _names[i % _names.length],
                'patientEmail': 'patient$i@example.com',
                'patientPhone': '082123456$i',
                'appointmentDate': _day(i - 4),
                'timePeriod': i.isEven ? 'morning' : 'afternoon',
                'timeSlot': '${9 + i % 8}:${i.isEven ? '00' : '30'}',
                'reason': [
                  'Persistent cough and shortness of breath at night',
                  'Follow-up',
                  'Chronic medication review',
                ][i % 3],
                'consultationFee': 450,
                'status':
                    i < 4 ? 'completed' : (i == 5 ? 'cancelled' : 'scheduled'),
                'doctorAccepted': i != 6,
              },
          ],
        },
  ),
  (
    r'/prescriptions/doctor/all',
    () => {
          'prescriptions': [
            for (var i = 0; i < 6; i++)
              {
                'id': 13 + i,
                'prescriptionNumber': 'RX-1792584626916-77E77B0${i}',
                'patient': _names[i % _names.length],
                'patientId': 20 + i,
                'appointmentId': 100 + i,
                'diagnosis':
                    'Community-acquired pneumonia with secondary wheeze',
                'status': [
                  'signed',
                  'draft',
                  'signed',
                  'revoked',
                  'signed',
                  'draft'
                ][i],
                'isDispensed': i == 2,
                'dispensedByPharmacyName':
                    i == 2 ? 'Bryanston Central Pharmacy' : null,
                'createdAt': _day(-i, 10),
              },
          ],
        },
  ),
  (
    r'/users/doctor/notifications',
    () => {
          'unreadCount': 3,
          'notifications': [
            for (var i = 0; i < 6; i++)
              {
                'id': i + 1,
                'type': [
                  'appointment_booked',
                  'payment_received',
                  'prescription_dispensed'
                ][i % 3],
                'title':
                    'New appointment booked by ${_names[i % _names.length]}',
                'body': 'Booked for ${9 + i}:00 on a weekday. Accept it from '
                    'Appointments so the patient knows it is confirmed.',
                'created_at': _day(-i, 9),
                'is_read': i > 2,
                'data': {'appointmentId': 100 + i},
              },
          ],
        },
  ),
  (
    r'/users/pharmacy/notifications',
    () => {
          'unreadCount': 2,
          'notifications': [
            for (var i = 0; i < 4; i++)
              {
                'id': i + 1,
                'type': 'order',
                'title': i.isEven ? 'New order to review' : 'Order cancelled',
                'body': i.isEven
                    ? '${_names[i % _names.length]} sent RX-179258462691$i '
                        '(2 medicines) and is claiming from medical aid. '
                        'Accept or decline it on Orders.'
                    : '${_names[i % _names.length]} cancelled order #${20 + i} '
                        '(RX-179258462691$i). There is nothing more to prepare '
                        'for it.',
                'created_at': _day(-i, 9),
                'is_read': i > 1,
                'data': {
                  'orderId': 20 + i,
                  'status': i.isEven ? 'pending' : 'cancelled',
                },
              },
          ],
        },
  ),
  (
    r'/users/doctor/payments/summary',
    () => {
          'totalPayments': 4,
          'completedPayments': 2,
          'completedAmount': 129900,
          'pendingPayments': 1,
          'pendingAmount': '13500.00',
          'failedPayments': 0,
          'cancelledPayments': 1,
          'currency': 'ZAR',
        },
  ),
  (
    r'/users/doctor/payments',
    () => {
          'payments': [
            for (var i = 0; i < 5; i++)
              {
                'paymentId': 58 - i,
                'appointmentId': 100 + i,
                'patientName': _names[i % _names.length],
                'service': 'consultation',
                'appointmentDate': _day(-i),
                'amount': '1450.00',
                'paymentMethod': [
                  'cash_on_arrival',
                  'stripe',
                  'medical_aid'
                ][i % 3],
                'paymentStatus': ['completed', 'pending', 'cancelled'][i % 3],
              },
          ],
          'pagination': {'total': 5},
        },
  ),
  (
    r'/users/doctor/profile',
    () => {
          'id': 17,
          'firstName': 'Thabo',
          'lastName': 'Nkosi',
          'email': 'thabo.nkosi@example.com',
          'phone': '0821234567',
          'specialization': 'General Practitioner',
          'clinicName': 'Sandton Family Clinic',
          'clinicAddress': '12 Rivonia Road',
          'city': 'Sandton',
          'consultationFee': 450,
        },
  ),

  // ─── A patient's record ────────────────────────────────────────────────────
  (
    r'/users/phr/\d+/access-status',
    () => {'status': 'granted', 'canRequest': false}
  ),
  (
    r'/users/phr/\d+/medications',
    () => [
          for (var i = 0; i < 4; i++)
            {
              'id': i + 1,
              'medication_name': 'Amoxicillin and clavulanic acid',
              'dosage': '875 mg / 125 mg',
              'frequency': 'Twice daily with meals',
              'route': 'oral',
              'start_date': _day(-30 - i),
              'end_date': i.isEven ? null : _day(-2),
              'reason': 'Community-acquired pneumonia',
              'prescribed_by': 'Dr Thabo Nkosi',
              'notes': 'Finish the course even if feeling better.',
            },
        ],
  ),
  (
    r'/users/phr/\d+/history',
    () => [
          for (var i = 0; i < 4; i++)
            {
              'id': i + 1,
              'record_type': 'consultation',
              'appointment_date': _day(-20 * (i + 1)),
              'status': 'completed',
              'provider_name': 'Dr Johannes van der Merwe',
              'specialization': 'Specialist Physician',
              'notes': 'Reviewed chest X-ray; follow-up in two weeks.',
            },
        ],
  ),
  (
    r'/users/phr/\d+/documents',
    () => [
          for (var i = 0; i < 3; i++)
            {
              'id': i + 1,
              'file_name': 'Chest X-ray report Netcare Milpark ${2026 - i}.pdf',
              'file_type': 'application/pdf',
              'file_size': 248000,
              'category': 'lab_result',
              'description': 'Radiology report',
              'upload_timestamp': _day(-i * 7),
            },
        ],
  ),
  (
    r'/users/phr/\d+/vitals',
    () => [
          {
            'measured_at': _day(-1, 9),
            'systolic_bp': 128,
            'diastolic_bp': 84,
            'heart_rate': 72,
            'weight_kg': 81.5,
            'bmi': 26.1,
            'oxygen_saturation': 97,
            'temperature_c': 36.8,
            'recorded_by_name': 'Dr Thabo Nkosi',
          },
        ],
  ),

  // ─── Pharmacy ──────────────────────────────────────────────────────────────
  (
    r'/orders/pharmacy/queue',
    () => {
          'orders': [for (var i = 0; i < 6; i++) _order(i)],
          'pagination': {'total': 6, 'limit': 20, 'offset': 0},
        },
  ),
  (
    r'/orders/\d+',
    () => {
          'order': {
            ..._order(0),
            'patient': {
              'name': 'Nomvula Mthembu-Khumalo',
              'email': 'nomvula.mthembu-khumalo@example.com',
              'phone': '0821234567',
            },
            'doctor': {'name': 'Dr Johannes van der Merwe'},
            'prescription': {
              'prescription_number': 'RX-1792584626916-77E77B0D',
              'diagnosis': 'Community-acquired pneumonia with secondary wheeze',
            },
            'items': [
              for (var i = 0; i < 3; i++)
                {
                  'id': i + 1,
                  'medicine_name': 'Amoxicillin and clavulanic acid',
                  'dosage': '875 mg / 125 mg',
                  'quantity': 14,
                  'prescribed_quantity': 14,
                  'unit_price': 189.5,
                  'subtotal': 2653,
                },
            ],
          },
          'history': [
            {
              'status': 'pending',
              'created_at': _day(-1, 9),
              'notes': 'Order received'
            },
            {
              'status': 'accepted',
              'created_at': _day(0, 9),
              'notes': 'Stock checked'
            },
          ],
        },
  ),
  (
    r'/orders/meta/statuses',
    () => {
          'statuses': ['pending', 'accepted', 'ready', 'dispensed', 'rejected'],
          'allowedTransitions': {
            'pending': ['accepted', 'rejected'],
          },
        },
  ),
  (
    r'/inventory',
    () => {
          'items': [
            for (var i = 0; i < 8; i++)
              {
                'id': i + 1,
                'medication_name': 'Amoxicillin and clavulanic acid',
                'generic_name': 'Co-amoxiclav',
                'sku': 'SKU-AMX-87512$i',
                'dosage': '875 mg / 125 mg',
                'unit': 'tablet',
                'pack_size': 14,
                'quantity_on_hand': [0, 4, 120, 36][i % 4],
                'low_stock_threshold': 10,
                'unit_price': '189.50',
                'expiry_date': _day(30 * (i - 1)),
                'supplier': 'Adcock Ingram Healthcare',
                'is_active': true,
                'lowStock': i % 4 == 1,
                'outOfStock': i % 4 == 0,
                'expiringSoon': i == 1,
                'expired': i == 0,
              },
          ],
          'pagination': {'total': 8, 'limit': 20, 'offset': 0},
        },
  ),
  (
    r'/inventory/meta/summary',
    () => {
          'totalActive': 128,
          'lowStock': 12,
          'outOfStock': 4,
          'expiringSoon': 7,
          'expired': 2,
        },
  ),
  (
    r'/prescriptions/pharmacy/(claimed|dispense-history)',
    () => {
          'prescriptions': [
            for (var i = 0; i < 5; i++)
              {
                'prescriptionId': 13 + i,
                'prescriptionNumber': 'RX-1792584626916-77E77B0$i',
                'patientName': _names[i % _names.length],
                'patientEmail': 'patient$i@example.com',
                'patientPhone': '082123456$i',
                'diagnosis':
                    'Community-acquired pneumonia with secondary wheeze',
                'claimedAt': _day(-i, 11),
                'medicines': [
                  {
                    'medicine_name': 'Amoxicillin and clavulanic acid',
                    'dosage': '875 mg / 125 mg',
                    'frequency': 'Twice daily with meals',
                    'quantity': 14,
                    'special_instructions': 'Take with food',
                  },
                ],
              },
          ],
        },
  ),
  (
    r'/prescriptions/pharmacy/medicines/\d+',
    () => {
          'medicines': [
            {
              'medicine_name': 'Amoxicillin and clavulanic acid',
              'dosage': '875 mg / 125 mg',
              'frequency': 'Twice daily with meals',
              'quantity': 14,
              'special_instructions': 'Take with food',
            },
          ],
        },
  ),
];

Map<String, Object?> _order(int i) => {
      'id': i + 1,
      'status': [
        'pending',
        'accepted',
        'ready',
        'dispensed',
        'rejected',
        'pending'
      ][i],
      'patient_first_name': _names[i % _names.length].split(' ').first,
      'patient_last_name':
          _names[i % _names.length].split(' ').skip(1).join(' '),
      'patient_phone': '0821234567',
      'prescription_number': 'RX-1792584626916-77E77B0$i',
      'fulfillment_type': i.isEven ? 'collection' : 'delivery',
      'payment_type': ['medical_aid', 'cash', 'card'][i % 3],
      'payment_status': 'pending',
      'total_amount': '2653.00',
      'patient_responsibility': '450.00',
      'pharmacy_notes': i == 1 ? 'Patient asked for the generic.' : null,
      'created_at': _day(-i, 10),
    };
