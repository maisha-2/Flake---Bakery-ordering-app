import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math';
import 'main.dart';

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({super.key});

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _areaController = TextEditingController();
  final _wayController = TextEditingController();
  final _buildingController = TextEditingController();
  final _cardNumberController = TextEditingController();
  final _cvvController = TextEditingController();
  final _expiryController = TextEditingController();
  
  String _deliveryOption = 'Delivery';
  String _paymentMethod = 'Cash';
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _isProcessing = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _areaController.dispose();
    _wayController.dispose();
    _buildingController.dispose();
    _cardNumberController.dispose();
    _cvvController.dispose();
    _expiryController.dispose();
    super.dispose();
  }

  String _generateOrderId() {
    final random = Random();
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString().substring(7);
    final randomNum = random.nextInt(9999).toString().padLeft(4, '0');
    return 'ORD-$timestamp$randomNum';
  }

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now().add(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color.fromARGB(255, 162, 193, 147),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _selectTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color.fromARGB(255, 162, 193, 147),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  Future<void> _placeOrder() async {
    if (_formKey.currentState!.validate()) {
      // Additional validations
      if (_deliveryOption == 'Pickup') {
        if (_selectedDate == null || _selectedTime == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please select pickup date and time!'),
              backgroundColor: Colors.red,
            ),
          );
          return;
        }
      }

      setState(() {
        _isProcessing = true;
      });

      try {
        final orderId = _generateOrderId();
        final cartItems = CartManager().cartItems;
        final subtotal = CartManager().totalPrice;
        final deliveryFee = _deliveryOption == 'Delivery' ? 0.49 : 0.0;
        final total = subtotal + deliveryFee;

        // Prepare order items
        List<Map<String, dynamic>> orderItems = cartItems.map((item) {
          return {
            'productId': item.productId,
            'name': item.name,
            'price': item.price,
            'quantity': item.quantity,
            'imageUrl': item.imageUrl,
          };
        }).toList();

        // Prepare order data
        Map<String, dynamic> orderData = {
          'orderId': orderId,
          'customerName': _nameController.text,
          'phoneNumber': _phoneController.text,
          'deliveryOption': _deliveryOption,
          'paymentMethod': _paymentMethod,
          'orderItems': orderItems,
          'subtotal': subtotal,
          'deliveryFee': deliveryFee,
          'total': total,
          'orderDate': FieldValue.serverTimestamp(),
        };

        // Add delivery-specific fields
        if (_deliveryOption == 'Delivery') {
          orderData['area'] = _areaController.text;
          orderData['wayNumber'] = _wayController.text;
          orderData['buildingNumber'] = _buildingController.text;
          orderData['fullAddress'] = '${_areaController.text}, Way ${_wayController.text}, Building ${_buildingController.text}';
        } else {
          orderData['pickupDate'] = _selectedDate!.toIso8601String();
          orderData['pickupTime'] = '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}';
        }

        // Add card details if payment is by card (in real app, never store full card details!)
        if (_paymentMethod == 'Card') {
          orderData['cardLastFourDigits'] = _cardNumberController.text.substring(_cardNumberController.text.length - 4);
        }

        // Save to Firebase
        await FirebaseFirestore.instance.collection('orders').add(orderData);

        // Create or update user document
        final userId = '${_nameController.text.trim().toLowerCase()}_${_phoneController.text.trim()}';
        final userRef = FirebaseFirestore.instance.collection('users').doc(userId);

        final userDoc = await userRef.get();

        if (userDoc.exists) {
          // User exists - update
          Map<String, dynamic> updates = {
            'lastOrderDate': FieldValue.serverTimestamp(),
            'orderIds': FieldValue.arrayUnion([orderId]),
          };
          
          // Add new address if delivery and not already saved
          if (_deliveryOption == 'Delivery') {
            final newAddress = '${_areaController.text}, Way ${_wayController.text}, Building ${_buildingController.text}';
            updates['addresses'] = FieldValue.arrayUnion([newAddress]);
          }
          
          await userRef.update(updates);
        } else {
          // New user - create
          Map<String, dynamic> userData = {
            'name': _nameController.text.trim(),
            'phoneNumber': _phoneController.text.trim(),
            'orderIds': [orderId],
            'createdAt': FieldValue.serverTimestamp(),
            'lastOrderDate': FieldValue.serverTimestamp(),
          };
          
          if (_deliveryOption == 'Delivery') {
            userData['addresses'] = ['${_areaController.text}, Way ${_wayController.text}, Building ${_buildingController.text}'];
          } else {
            userData['addresses'] = [];
          }
          
          await userRef.set(userData);
        }

        setState(() {
          _isProcessing = false;
        });

        // Clear cart
        CartManager().clearCart();

        // Show success dialog
        if (mounted) {
          _showSuccessDialog(orderId);
        }
      } catch (e) {
        setState(() {
          _isProcessing = false;
        });
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error placing order: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  void _showSuccessDialog(String orderId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  color: Color(0xFFE8F4E8),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle,
                  color: Color(0xFF6B8E23),
                  size: 60,
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Order Placed Successfully!',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF8B5E3C),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF9F2ED),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Order ID',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF9B9B9B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      orderId,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFB8885C),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Thank you for your order!\nWe will contact you shortly.',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[700],
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  CartManager().clearCart();
                  Navigator.of(context).pop();
                  Navigator.of(context).popUntil((route) => route.isFirst);
                  
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB8885C),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Back to Home',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = CartManager().totalPrice;
    final deliveryFee = _deliveryOption == 'Delivery' ? 0.49 : 0.0;
    final total = subtotal + deliveryFee;

    return Scaffold(
      backgroundColor: const Color(0xFFF9F2ED),
      appBar: AppBar(
        backgroundColor: const Color.fromARGB(255, 162, 193, 147),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Checkout',
          style: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Customer Details Section
              const Text(
                'Customer Details',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF8B5E3C),
                ),
              ),
              const SizedBox(height: 16),

              // Name
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: const Icon(Icons.person_outline, color: Color.fromARGB(255, 162, 193, 147)),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter your name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Phone Number
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: 'Phone Number',
                  prefixIcon: const Icon(Icons.phone_outlined, color: Color.fromARGB(255, 162, 193, 147)),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Please enter your phone number';
                  }
                  if (value.length < 8) {
                    return 'Please enter a valid phone number';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),

              // Delivery Option
              const Text(
                'Delivery Option',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF8B5E3C),
                ),
              ),
              const SizedBox(height: 12),
              
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _deliveryOption = 'Delivery';
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _deliveryOption == 'Delivery' 
                              ? Color(0xFFB8885C)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _deliveryOption == 'Delivery'
                                ? Color(0xFFB8885C)
                                : Colors.grey.shade300,
                            width: 2,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.delivery_dining,
                              color: _deliveryOption == 'Delivery' 
                                  ? Colors.white 
                                  : const Color.fromARGB(255, 162, 193, 147),
                              size: 32,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Delivery',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: _deliveryOption == 'Delivery' 
                                    ? Colors.white 
                                    : const Color(0xFF8B5E3C),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _deliveryOption = 'Pickup';
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _deliveryOption == 'Pickup' 
                              ? Color(0xFFB8885C)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _deliveryOption == 'Pickup'
                                ? Color(0xFFB8885C)
                                : Colors.grey.shade300,
                            width: 2,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.shopping_bag_outlined,
                              color: _deliveryOption == 'Pickup' 
                                  ? Colors.white 
                                  : const Color.fromARGB(255, 162, 193, 147),
                              size: 32,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Pickup',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: _deliveryOption == 'Pickup' 
                                    ? Colors.white 
                                    : const Color(0xFF8B5E3C),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Conditional Fields
              if (_deliveryOption == 'Delivery') ...[
                // Area
                TextFormField(
                  controller: _areaController,
                  decoration: InputDecoration(
                    labelText: 'Area',
                    prefixIcon: const Icon(Icons.location_city, color: Color.fromARGB(255, 162, 193, 147)),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (value) {
                    if (_deliveryOption == 'Delivery' && (value == null || value.isEmpty)) {
                      return 'Please enter area';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                
                // Way Number
                TextFormField(
                  controller: _wayController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Way Number',
                    prefixIcon: const Icon(Icons.signpost, color: Color.fromARGB(255, 162, 193, 147)),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (value) {
                    if (_deliveryOption == 'Delivery' && (value == null || value.isEmpty)) {
                      return 'Please enter way number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                
                // Building Number
                TextFormField(
                  controller: _buildingController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Building Number',
                    prefixIcon: const Icon(Icons.home_outlined, color: Color.fromARGB(255, 162, 193, 147)),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (value) {
                    if (_deliveryOption == 'Delivery' && (value == null || value.isEmpty)) {
                      return 'Please enter building number';
                    }
                    return null;
                  },
                ),
              ] else ...[
                // Pickup Date and Time
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: _selectDate,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today, color: Color.fromARGB(255, 162, 193, 147)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _selectedDate == null
                                      ? 'Select Date'
                                      : '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}',
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: _selectedDate == null 
                                        ? Colors.grey[600] 
                                        : const Color(0xFF8B5E3C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GestureDetector(
                        onTap: _selectTime,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.access_time, color: Color.fromARGB(255, 162, 193, 147)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  _selectedTime == null
                                      ? 'Select Time'
                                      : _selectedTime!.format(context),
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: _selectedTime == null 
                                        ? Colors.grey[600] 
                                        : const Color(0xFF8B5E3C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 24),

              // Payment Method
              const Text(
                'Payment Method',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF8B5E3C),
                ),
              ),
              const SizedBox(height: 12),
              
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _paymentMethod = 'Cash';
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _paymentMethod == 'Cash' 
                              ? const Color.fromARGB(255, 162, 193, 147) 
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _paymentMethod == 'Cash'
                                ? const Color.fromARGB(255, 162, 193, 147)
                                : Colors.grey.shade300,
                            width: 2,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.money,
                              color: _paymentMethod == 'Cash' 
                                  ? Colors.white 
                                  : const Color(0xFF6B8E23),
                              size: 32,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Cash',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: _paymentMethod == 'Cash' 
                                    ? Colors.white 
                                    : const Color(0xFF8B5E3C),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _paymentMethod = 'Card';
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _paymentMethod == 'Card' 
                              ? const Color.fromARGB(255, 162, 193, 147)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _paymentMethod == 'Card'
                                ? const Color.fromARGB(255, 162, 193, 147)
                                : Colors.grey.shade300,
                            width: 2,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              Icons.credit_card,
                              color: _paymentMethod == 'Card' 
                                  ? Colors.white 
                                  : const Color(0xFF6B8E23),
                              size: 32,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Card',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: _paymentMethod == 'Card' 
                                    ? Colors.white 
                                    : const Color(0xFF8B5E3C),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Card Details (if Card is selected)
              if (_paymentMethod == 'Card') ...[
                // Card Number
                TextFormField(
                  controller: _cardNumberController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(16),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Card Number',
                    prefixIcon: const Icon(Icons.credit_card, color: Color(0xFF6B8E23)),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (value) {
                    if (_paymentMethod == 'Card' && (value == null || value.isEmpty)) {
                      return 'Please enter card number';
                    }
                    if (_paymentMethod == 'Card' && value!.length < 16) {
                      return 'Card number must be 16 digits';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                Row(
                  children: [
                    // CVV
                    Expanded(
                      child: TextFormField(
                        controller: _cvvController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(3),
                        ],
                        decoration: InputDecoration(
                          labelText: 'CVV',
                          prefixIcon: const Icon(Icons.lock_outline, color: Color(0xFF6B8E23)),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        validator: (value) {
                          if (_paymentMethod == 'Card' && (value == null || value.isEmpty)) {
                            return 'Required';
                          }
                          if (_paymentMethod == 'Card' && value!.length != 3) {
                            return '3 digits';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Expiry Date
                    Expanded(
                      child: TextFormField(
  controller: _expiryController,
  keyboardType: TextInputType.number,
  maxLength: 5,
  decoration: InputDecoration(
    labelText: 'Expiry Date (MM/YY)',
    hintText: '12/25',
    counterText: '',
    prefixIcon: const Icon(Icons.calendar_today, color: Color(0xFF6B8E23)),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
  ),
  onChanged: (value) {
    // Auto add / after 2 digits
    if (value.length == 2 && !value.contains('/')) {
      _expiryController.text = '$value/';
      _expiryController.selection = TextSelection.fromPosition(
        TextPosition(offset: _expiryController.text.length),
      );
    }
  },
  validator: (value) {
    if (_paymentMethod == 'Card') {
      if (value == null || value.isEmpty) {
        return 'Please enter expiry date';
      }
      
      if (!value.contains('/') || value.length != 5) {
        return 'Format: MM/YY (e.g. 12/25)';
      }
      
      final parts = value.split('/');
      final month = int.tryParse(parts[0]);
      final year = int.tryParse(parts[1]);
      
      if (month == null || year == null) {
        return 'Invalid date';
      }
      
      if (month < 1 || month > 12) {
        return 'Month must be 01-12';
      }
      
      // Check if expired
      final now = DateTime.now();
      final currentYear = now.year % 100; // Last 2 digits of year
      final currentMonth = now.month;
      
      if (year < currentYear) {
        return 'Card has expired';
      }
      
      if (year == currentYear && month < currentMonth) {
        return 'Card has expired';
      }
    }
    return null;
  },
),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],

              // Order Summary
              const Divider(height: 40),
              const Text(
                'Order Summary',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF8B5E3C),
                ),
              ),
              const SizedBox(height: 16),

              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Subtotal:', style: TextStyle(fontSize: 15)),
                        Text(
                          'OMR ${subtotal.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Delivery Fee:', style: TextStyle(fontSize: 15)),
                        Text(
                          'OMR ${deliveryFee.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total:',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF8B5E3C),
                          ),
                        ),
                        Text(
                          'OMR ${total.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFB8885C),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Place Order Button
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isProcessing ? null : _placeOrder,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF8B4513),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                    disabledBackgroundColor: Colors.grey,
                  ),
                  child: _isProcessing
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'Place Order',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}