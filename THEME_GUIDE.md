# Zudex Theme & Login Guide

This guide provides a complete, professional theme and a beautiful login page design for all Zudex apps (User, Rider, Vendor). Use these styles and code samples for a unified, modern experience.

---

## Theme Colors
- **Primary:** #2563EB (Blue)
- **Accent:** #F59E42 (Orange)
- **Background:** #F7F8FA (Light Gray)
- **Surface:** #FFFFFF (White)
- **Text Primary:** #222B45
- **Text Secondary:** #6E7A8A
- **Border:** #E5E7EB

## Fonts
- Google Fonts: Inter, Nunito, or Roboto
- Font weights: 400 (Regular), 600 (SemiBold), 700 (Bold)

## AppBar & Navigation
- AppBar: Primary color, white bold text
- Navigation bar: White background, primary color for selected icon

## Buttons
- Elevated: Primary color, white text, rounded corners
- Outlined: Border primary color, text primary color

## Cards & Containers
- Rounded corners: 14-16px
- Subtle shadow: Primary color, 8% opacity

## Iconography
- Material or Feather Icons
- Icon color: Primary or Text Secondary

## Splash Screen Animation
- Fade-in or scale-up logo animation
- Duration: 1.2s
- Example:
```dart
AnimatedScale(
  scale: visible ? 1.0 : 0.8,
  duration: Duration(milliseconds: 1200),
  child: Image.asset('assets/logo.png'),
)
```

---

## Opening (Splash/Onboarding) Page Design
- Background: White
- Centered animated icon (bike in colored circle, Material icon)
- Subtle shadow under icon (primary color, 40% opacity)
- Animated up/down movement (1200ms)
- Fade-in for all content (800ms)
- Four small store icons around main icon (Material icons)
- Title: Large "Zudex" text, primary color, bold
- Subtitle: "Built for your city" (body text)
- Padding: 32px horizontal
- After 3 seconds, auto-navigate to login or home

### Example Flutter Widget
```dart
class ZudexOnboardingPage extends StatefulWidget {
  @override
  State<ZudexOnboardingPage> createState() => _ZudexOnboardingPageState();
}

class _ZudexOnboardingPageState extends State<ZudexOnboardingPage> with TickerProviderStateMixin {
  late AnimationController _bikeController;
  late AnimationController _fadeController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _bikeController = AnimationController(vsync: this, duration: Duration(milliseconds: 1200))..repeat(reverse: true);
    _fadeController = AnimationController(vsync: this, duration: Duration(milliseconds: 800));
    _fadeAnim = CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _fadeController.forward();
    Future.delayed(Duration(seconds: 3), () {
      // Navigate to login or home
    });
  }

  @override
  void dispose() {
    _bikeController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  Widget _buildStoreIcon(double angle) {
    return Positioned(
      left: 80 + 60 * cos(angle),
      top: 80 + 60 * sin(angle),
      child: Icon(Icons.store_mall_directory, color: Color(0xFF2563EB), size: 28),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        height: 160,
                        width: 160,
                        child: Stack(
                          children: [
                            _buildStoreIcon(0),
                            _buildStoreIcon(pi / 2),
                            _buildStoreIcon(pi),
                            _buildStoreIcon(3 * pi / 2),
                          ],
                        ),
                      ),
                      AnimatedBuilder(
                        animation: _bikeController,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(0, -10 * _bikeController.value),
                            child: Container(
                              padding: EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: Color(0xFF2563EB),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0xFF2563EB).withOpacity(0.4),
                                    blurRadius: 20,
                                    offset: Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Icon(Icons.pedal_bike_rounded, color: Colors.white, size: 48),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  SizedBox(height: 48),
                  Text('Zudex', style: TextStyle(fontSize: 44, fontWeight: FontWeight.bold, color: Color(0xFF2563EB), letterSpacing: 0.6)),
                  SizedBox(height: 8),
                  Text('Built For your City', style: Theme.of(context).textTheme.bodyMedium, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
```

---

## 100% Professional Login Page Design

- Centered card, max width 400px, rounded corners (16px), shadow
- Animated logo at top (scale/fade-in)
- Title: "Sign in to Zudex" (bold, primary color)
- Phone number input: rounded, border primary color
- OTP input: spaced boxes, accent border
- Continue button: full width, primary color, white text, rounded
- Register link: accent color, underline
- Social login icons (optional): circular, subtle shadow
- Responsive: Padding 24px, adapts to all screens
- Beautiful open animation: Fade in card and logo together

### Example Flutter Login Page
```dart
class ZudexLoginPage extends StatefulWidget {
  @override
  State<ZudexLoginPage> createState() => _ZudexLoginPageState();
}

class _ZudexLoginPageState extends State<ZudexLoginPage> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _cardAnim;
  late Animation<double> _logoAnim;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: Duration(milliseconds: 1200));
    _cardAnim = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _logoAnim = CurvedAnimation(parent: _controller, curve: Interval(0.0, 0.7, curve: Curves.easeOut));
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Color(0xFFF7F8FA),
      body: Center(
        child: FadeTransition(
          opacity: _cardAnim,
          child: Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 6,
            child: Container(
              width: 400,
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScaleTransition(
                    scale: _logoAnim,
                    child: Image.asset('assets/logo.png', height: 64),
                  ),
                  SizedBox(height: 18),
                  Text('Sign in to Zudex', style: theme.textTheme.titleLarge?.copyWith(color: Color(0xFF2563EB), fontWeight: FontWeight.bold)),
                  SizedBox(height: 18),
                  TextField(
                    decoration: InputDecoration(
                      labelText: 'Phone Number',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Color(0xFF2563EB))),
                    ),
                    keyboardType: TextInputType.phone,
                  ),
                  SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: () {},
                    style: ElevatedButton.styleFrom(
                      minimumSize: Size(double.infinity, 48),
                      backgroundColor: Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text('Continue'),
                  ),
                  SizedBox(height: 12),
                  TextButton(
                    onPressed: () {},
                    child: Text("Don't have an account? Register", style: TextStyle(color: Color(0xFFF59E42), decoration: TextDecoration.underline)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
```

---

## Login Page Design (User App Style)
- Large "Zudex" text logo, centered, bold, primary color (#2563EB)
- Subtitle: "Built For your City" (body text)
- Title: "Login to Zudex" (title text)
- Phone number input:
  - Rounded container, white background, border color: outline
  - 🇮🇳 +91 prefix, left side
  - TextFormField, maxLength 10, digits only
- Button: "Get OTP"
  - Full width, primary color background, white text, rounded corners
- Terms and Conditions: body text, underline for link
- Footer: "Powered by Zudex" (primary color, bold)
- Padding: 20-24px horizontal
- No card, no image logo, no animation
- Clean, flat, modern layout

### Example Flutter Widget
```dart
class ZudexLoginPage extends StatefulWidget {
  @override
  State<ZudexLoginPage> createState() => _ZudexLoginPageState();
}

class _ZudexLoginPageState extends State<ZudexLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 24, 20, 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Zudex', textAlign: TextAlign.center, style: theme.textTheme.headlineLarge?.copyWith(color: Color(0xFF2563EB), fontWeight: FontWeight.w800, fontSize: 48, letterSpacing: 0.6)),
                SizedBox(height: 8),
                Text('Built For your City', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                SizedBox(height: 32),
                Text('Login to Zudex', textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                SizedBox(height: 8),
                Text('Enter your phone number to continue', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                SizedBox(height: 24),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.colorScheme.outline),
                  ),
                  padding: EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        child: Row(
                          children: [
                            Text('🇮🇳', style: TextStyle(fontSize: 22)),
                            SizedBox(width: 6),
                            Text('+91', style: theme.textTheme.titleMedium),
                          ],
                        ),
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: TextFormField(
                          controller: _phoneController,
                          keyboardType: TextInputType.number,
                          maxLength: 10,
                          decoration: InputDecoration(
                            hintText: 'Mobile number',
                            counterText: '',
                            border: InputBorder.none,
                          ),
                          validator: (value) {
                            final digitsOnly = (value ?? '').trim().replaceAll(RegExp(r'\D'), '');
                            if (digitsOnly.length != 10) {
                              return 'Enter valid 10-digit number';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _loading ? null : () {},
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Color(0xFF2563EB),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text('Get OTP'),
                  ),
                ),
                SizedBox(height: 14),
                Text.rich(
                  TextSpan(
                    text: 'By continuing, you agree to our ',
                    style: theme.textTheme.bodySmall,
                    children: [
                      TextSpan(
                        text: 'Terms and Conditions',
                        style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, decoration: TextDecoration.underline),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 32),
                Text.rich(
                  TextSpan(
                    text: 'Powered by ',
                    style: theme.textTheme.bodySmall,
                    children: [
                      TextSpan(
                        text: 'Zudex',
                        style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: Color(0xFF2563EB)),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
```

---

**Use this login page design and color theme for all Zudex apps.**
`````
<userPrompt>
Provide the fully rewritten file, incorporating the suggested code change. You must produce the complete file.
</userPrompt>
