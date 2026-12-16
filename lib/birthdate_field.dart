import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'app_tokens.dart';
import 'constants.dart';

/// ช่องเลือกวันเกิด (แตะแล้วเปิดตัวเลือกวันที่) — ใช้ร่วมกับ Form ได้
/// เก็บใน Firestore เป็น Timestamp ที่ฟิลด์ `User_birthdate`
///
/// - `required: true` → ต้องเลือกวันที่ก่อนผ่าน `Form.validate()` และไม่มีปุ่มล้างค่า
/// - `required: false` → ไม่บังคับ และล้างค่าได้
class BirthdateField extends FormField<DateTime> {
  BirthdateField({
    super.key,
    required DateTime? value,
    required ValueChanged<DateTime?> onChanged,
    required String label,
    /// ใส่แล้ว = ไม่มี label ลอยในช่อง (ใช้คู่กับ FieldLabel เหนือช่อง แบบ mockup Hero A)
    String? hint,
    bool required = false,
    String requiredMessage = 'Select your birthdate',
  }) : super(
          initialValue: value,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: required ? (v) => v == null ? requiredMessage : null : null,
          builder: (state) {
            final context = state.context;
            final tk = context.sak;
            final current = value; // ค่าล่าสุดจาก parent (rebuild ทุกครั้งที่ setState)

            Future<void> pick() async {
              final now = DateTime.now();
              final picked = await showDatePicker(
                context: context,
                initialDate: current ?? DateTime(now.year - 20, now.month, now.day),
                firstDate: DateTime(1900),
                lastDate: now,
              );
              if (picked != null) {
                state.didChange(picked);
                onChanged(picked);
              }
            }

            return InkWell(
              borderRadius: BorderRadius.circular(AppRadius.button),
              onTap: pick,
              child: InputDecorator(
                isEmpty: current == null,
                decoration: InputDecoration(
                  labelText: hint == null ? label : null,
                  hintText: hint,
                  labelStyle: TextStyle(fontFamily: AppConstants.fontFamily, color: tk.text3),
                  hintStyle: TextStyle(fontFamily: AppConstants.fontFamily, color: tk.text3),
                  prefixIcon: Icon(hint == null ? Icons.cake_outlined : Icons.calendar_today_outlined, color: hint == null ? tk.primaryText : tk.text2, size: 20),
                  errorText: state.errorText,
                  suffixIcon: (current == null || required)
                      ? Icon(hint == null ? Icons.calendar_today_outlined : Icons.expand_more_rounded, size: hint == null ? 18 : 22, color: tk.text3)
                      : IconButton(
                          icon: Icon(Icons.close_rounded, size: 20, color: tk.text3),
                          tooltip: 'Clear',
                          onPressed: () {
                            state.didChange(null);
                            onChanged(null);
                          },
                        ),
                ),
                child: Text(
                  current == null ? '' : DateFormat('d MMM y').format(current),
                  style: TextStyle(color: tk.ink, fontSize: 16),
                ),
              ),
            );
          },
        );
}
