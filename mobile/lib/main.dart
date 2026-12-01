import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

const String baseUrl = 'http://127.0.0.1:8000';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Currency Exchange',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
        ),
        scaffoldBackgroundColor: const Color(0xFFF0F4F8),
        useMaterial3: true,
      ),
      home: const LoginPage(),
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool isRegister = false;
  bool isLoading = false;
  String message = '';

  Future<void> authenticate() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() {
        message = 'Please enter email and password';
      });
      return;
    }

    setState(() {
      isLoading = true;
      message = '';
    });

    try {
      final endpoint =
          isRegister ? '/auth/register' : '/auth/login';

      final response = await http.post(
        Uri.parse('$baseUrl$endpoint'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
        }),
      ).timeout(const Duration(seconds: 15));

      final data = jsonDecode(response.body);

      if (!mounted) return;

      if (isRegister && response.statusCode == 201) {
        setState(() {
          isRegister = false;
          message = 'Registration successful. Please login.';
        });
      } else if (!isRegister &&
          response.statusCode == 200) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => DashboardPage(
              token: data['access_token'],
              email: email,
            ),
          ),
        );
      } else {
        setState(() {
          message = data['detail']?.toString() ??
              'Authentication failed';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        message = 'Connection error. Check backend server.';
      });
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              children: [
                const Icon(
                  Icons.currency_exchange,
                  size: 85,
                  color: Colors.blue,
                ),
                const SizedBox(height: 24),
                const Text(
                  'Currency Exchange',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  isRegister
                      ? 'Create your account'
                      : 'Welcome back! Sign in to continue.',
                  style: const TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 35),
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Password',
                    prefixIcon: Icon(Icons.lock_outline),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : authenticate,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade800,
                      foregroundColor: Colors.white,
                    ),
                    child: isLoading
                        ? const CircularProgressIndicator()
                        : Text(isRegister ? 'Register' : 'Login'),
                  ),
                ),
                TextButton(
                  onPressed: isLoading
                      ? null
                      : () {
                          setState(() {
                            isRegister = !isRegister;
                            message = '';
                          });
                        },
                  child: Text(
                    isRegister
                        ? 'Already have an account? Login'
                        : "Don't have an account? Register",
                  ),
                ),
                if (message.isNotEmpty)
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: message.startsWith('Registration successful')
                          ? Colors.green
                          : Colors.red,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardPage extends StatefulWidget {
  final String token;
  final String email;

  const DashboardPage({
    super.key,
    required this.token,
    required this.email,
  });

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  List<dynamic> balances = [];
  List<dynamic> rates = [];

  String effectiveDate = '';
  String error = '';
  bool isLoading = true;
  bool isAddingFunds = false;
  bool isExchanging = false;

  Map<String, String> get headers => {
        'Authorization': 'Bearer ${widget.token}',
        'Content-Type': 'application/json',
      };

  @override
  void initState() {
    super.initState();
    loadDashboard();
  }

  void logout() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => const LoginPage(),
      ),
    );
  }

  Future<void> loadDashboard() async {
    setState(() {
      isLoading = true;
      error = '';
    });

    try {
      final walletResponse = await http.get(
        Uri.parse('$baseUrl/wallet'),
        headers: headers,
      ).timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (walletResponse.statusCode == 401) {
        logout();
        return;
      }

      if (walletResponse.statusCode != 200) {
        throw Exception('Unable to load wallet');
      }

      final walletData = jsonDecode(walletResponse.body);

      setState(() {
        balances = walletData['balances'] ?? [];
      });

      final ratesResponse = await http.get(
        Uri.parse('$baseUrl/rates'),
      ).timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (ratesResponse.statusCode != 200) {
        throw Exception('Unable to load exchange rates');
      }

      final ratesData = jsonDecode(ratesResponse.body);

      setState(() {
        rates = ratesData['rates'] ?? [];
        effectiveDate = ratesData['effective_date'] ?? '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = 'Unable to load all data. Please refresh.';
      });
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  Future<void> addFunds() async {
    String amountText = '';
    String? validationError;

    final amount = await showDialog<double>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: const Text('Add Funds'),
          content: TextField(
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            onChanged: (value) {
              updateDialog(() {
                amountText = value;
                validationError = null;
              });
            },
            decoration: InputDecoration(
              labelText: 'Amount in PLN',
              border: const OutlineInputBorder(),
              errorText: validationError,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final value = double.tryParse(
                  amountText.trim().replaceAll(',', '.'),
                );

                if (value == null ||
                    !value.isFinite ||
                    value <= 0) {
                  updateDialog(() {
                    validationError =
                        'Enter a valid positive amount';
                  });
                  return;
                }

                Navigator.pop(dialogContext, value);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );

    if (amount == null || !mounted) return;

    setState(() => isAddingFunds = true);

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/wallet/add-funds'),
        headers: headers,
        body: jsonEncode({'amount': amount}),
      ).timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (response.statusCode == 401) {
        logout();
        return;
      }

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Funds added successfully!'),
            backgroundColor: Colors.green,
          ),
        );

        await loadDashboard();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              data['detail']?.toString() ?? 'Operation failed',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Result unknown. Refresh balance before retrying.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => isAddingFunds = false);
      }
    }
  }
  Future<void> exchangeCurrency() async {
    String target = 'USD';
    String amountText = '';
    String? validationError;
    final request = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: const Text('Exchange Currency'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Available: $plnBalance PLN'),
              const SizedBox(height: 16),
              DropdownButton<String>(
                isExpanded: true,
                value: target,
                items: ['USD', 'EUR', 'CHF', 'GBP'].map((code) =>
                  DropdownMenuItem(value: code, child: Text(code))).toList(),
                onChanged: (value) {
                  if (value != null) updateDialog(() => target = value);
                },
              ),
              TextField(
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (value) => amountText = value,
                decoration: InputDecoration(
                  labelText: 'Amount in PLN',
                  errorText: validationError,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                final text = amountText.trim().replaceAll(',', '.');
                final amount = double.tryParse(text);
                if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(text) || amount == null || !amount.isFinite || amount <= 0 || amount > (double.tryParse(plnBalance) ?? 0)) {
                  updateDialog(() => validationError = 'Enter a valid amount within your balance');
                  return;
                }
                Navigator.pop(dialogContext, {'from_currency': 'PLN', 'to_currency': target, 'amount': text});
              },
              child: const Text('Exchange'),
            ),
          ],
        ),
      ),
    );
    if (request == null || !mounted) return;
    setState(() => isExchanging = true);
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/exchange'),
        headers: headers,
        body: jsonEncode(request),
      ).timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (response.statusCode == 401) { logout(); return; }
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Received ${data['received_amount']} ${data['to_currency']}'),
          backgroundColor: Colors.green,
        ));
        await loadDashboard();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['detail']?.toString() ?? 'Exchange failed')));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Result unknown. Refresh balance before retrying.')));
    } finally {
      if (mounted) setState(() => isExchanging = false);
    }
  }

  String currencyName(String code) {
    switch (code) {
      case 'USD':
        return 'US Dollar';
      case 'EUR':
        return 'Euro';
      case 'CHF':
        return 'Swiss Franc';
      case 'GBP':
        return 'British Pound';
      case 'PLN':
        return 'Polish Zloty';
      default:
        return code;
    }
  }

  String currencyFlag(String code) {
    switch (code) {
      case 'USD':
        return '🇺🇸';
      case 'EUR':
        return '🇪🇺';
      case 'CHF':
        return '🇨🇭';
      case 'GBP':
        return '🇬🇧';
      case 'PLN':
        return '🇵🇱';
      default:
        return '💱';
    }
  }

  String get plnBalance {
    for (final wallet in balances) {
      if (wallet['currency'] == 'PLN') {
        return double.parse(
          wallet['balance'].toString(),
        ).toStringAsFixed(2);
      }
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Currency Exchange'),
        backgroundColor: Colors.blue.shade800,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: isLoading || isAddingFunds || isExchanging
                ? null
                : loadDashboard,
          ),
          IconButton(
            tooltip: 'Logout',
            icon: const Icon(Icons.logout),
            onPressed: logout,
          ),
        ],
      ),
      body: isLoading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    const Text(
                      'Welcome back!',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      widget.email,
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 24),
                    if (error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          error,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.blue.shade800,
                            Colors.blue.shade500,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.account_balance_wallet,
                            color: Colors.white,
                            size: 32,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Available PLN Balance',
                            style: TextStyle(color: Colors.white70),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$plnBalance PLN',
                            style: const TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: isAddingFunds || isExchanging
                                  ? null
                                  : addFunds,
                              icon: const Icon(Icons.add),
                              label: Text(
                                isAddingFunds
                                    ? 'Processing...'
                                    : 'Add Funds',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: isAddingFunds || isExchanging ? null : exchangeCurrency,
                      icon: const Icon(Icons.currency_exchange),
                      label: Text(isExchanging ? 'Processing...' : 'Exchange Currency'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: isAddingFunds || isExchanging ? null : () {
                        Navigator.push(context, MaterialPageRoute(
                          builder: (_) => TransactionHistoryPage(token: widget.token),
                        ));
                      },
                      icon: const Icon(Icons.history),
                      label: const Text('Transaction History'),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'My Wallets',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...balances.map(
                      (wallet) => Card(
                        child: ListTile(
                          leading: Text(
                            currencyFlag(wallet['currency']),
                            style: const TextStyle(fontSize: 30),
                          ),
                          title: Text(wallet['currency']),
                          subtitle: Text(
                            currencyName(wallet['currency']),
                          ),
                          trailing: Text(
                            double.parse(
                              wallet['balance'].toString(),
                            ).toStringAsFixed(2),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    const Text(
                      'Exchange Rates',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Source: National Bank of Poland (NBP)\n'
                      'Updated: $effectiveDate',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 12),
                    ...rates.map(
                      (rate) => Card(
                        child: ListTile(
                          leading: Text(
                            currencyFlag(rate['currency']),
                            style: const TextStyle(fontSize: 30),
                          ),
                          title: Text(
                            rate['currency'],
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            currencyName(rate['currency']),
                          ),
                          trailing: Text(
                            '${rate['rate']} PLN',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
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
  }
}


class TransactionHistoryPage extends StatefulWidget {
  final String token;
  const TransactionHistoryPage({super.key, required this.token});

  @override
  State<TransactionHistoryPage> createState() => _TransactionHistoryPageState();
}

class _TransactionHistoryPageState extends State<TransactionHistoryPage> {
  late Future<List<dynamic>> history;

  @override
  void initState() {
    super.initState();
    history = loadTransactions();
  }

  Future<List<dynamic>> loadTransactions() async {
    final response = await http.get(
      Uri.parse('$baseUrl/transactions'),
      headers: {'Authorization': 'Bearer ${widget.token}'},
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode == 401) {
      throw Exception('Session expired. Please log in again.');
    }
    if (response.statusCode != 200) {
      throw Exception('Unable to load transactions.');
    }
    final data = jsonDecode(response.body);
    return List<dynamic>.from(data['transactions']);
  }

  void refresh() {
    setState(() => history = loadTransactions());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transaction History'),
        backgroundColor: Colors.blue.shade800,
        foregroundColor: Colors.white,
        actions: [IconButton(onPressed: refresh, icon: const Icon(Icons.refresh), tooltip: 'Refresh')],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: history,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [Text(snapshot.error.toString()), TextButton(onPressed: refresh, child: const Text('Retry'))],
            ));
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('No transactions yet.'));
          }
          return Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                final type = item['type'];
                final outgoing = type == 'EXCHANGE_OUT';
                final color = outgoing ? Colors.red.shade700 : Colors.green.shade700;
                final title = type == 'DEPOSIT' ? 'Deposit' : outgoing ? 'Currency sent' : type == 'EXCHANGE_IN' ? 'Currency received' : type.toString();
                final amount = double.tryParse(item['amount'].toString())?.toStringAsFixed(2) ?? item['amount'].toString();
                final date = (item['created_at'] ?? '').toString().replaceFirst('T', ' ');
                return Card(child: ListTile(
                  leading: Icon(outgoing ? Icons.arrow_upward : Icons.arrow_downward, color: color),
                  title: Text(title),
                  subtitle: Text(date),
                  trailing: Text('${outgoing ? '-' : '+'}$amount ${item['currency']}', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
                ));
              },
            ),
          ));
        },
      ),
    );
  }
}
