import os

files = [
    r'd:\KHIVISION\Mobile-App\lib\screens\admin_dashboard.dart',
    r'd:\KHIVISION\Mobile-App\lib\screens\department_screen.dart',
    r'd:\KHIVISION\Mobile-App\lib\screens\hospital_screen.dart',
    r'd:\KHIVISION\Mobile-App\lib\screens\super_admin_screen.dart',
]

for f in files:
    if os.path.exists(f):
        with open(f, 'r', encoding='utf8') as file:
            content = file.read()
            
        new_content = content.replace(
            "NavigationService.navigateWithReplacement(RouteNames.roleSelection)", 
            "context.read<AuthProvider>().logout()"
        )
        
        if new_content != content:
            # Need to ensure provider is imported if using context.read
            if "import 'package:provider/provider.dart';" not in new_content:
                new_content = "import 'package:provider/provider.dart';\n" + new_content
            if "import 'package:incident_reporting_app/provider/auth_provider.dart';" not in new_content:
                new_content = "import 'package:incident_reporting_app/provider/auth_provider.dart';\n" + new_content
                
            with open(f, 'w', encoding='utf8') as file:
                file.write(new_content)
            print(f"Updated {f}")
        else:
            print(f"No changes needed for {f}")
    else:
        print(f"File not found: {f}")
