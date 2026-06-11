const fs = require('fs');
const path = require('path');

const screensDir = 'd:/KHIVISION/Mobile-App/lib/screens';
const files = fs.readdirSync(screensDir).filter(f => f.endsWith('.dart'));

files.forEach(file => {
    let filePath = path.join(screensDir, file);
    let content = fs.readFileSync(filePath, 'utf8');
    let original = content;

    // Fix const before context.watch
    // This regex looks for 'const ' followed by some widget name, then eventually context.watch before the end of the widget block.
    // A simpler approach: Just remove 'const ' if it precedes Text(context.watch
    content = content.replace(/const\s+(Text\(\s*context\.watch)/g, '');
    content = content.replace(/const\s+(Expanded\(\s*child:\s*Column\(\s*.*?children:\s*\[\s*Text\(\s*context\.watch)/gs, 'Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(context.watch');
    content = content.replace(/const\s+(Expanded\(\s*child:\s*Column\(\s*crossAxisAlignment:[^]*?children:\s*\[\s*Text\(\s*context\.watch)/gs, (match, p1) => p1);
    
    // Catch-all for const Column or const Row containing context.watch
    content = content.replace(/const\s+((?:Column|Row|Expanded|Padding|Center|Align)\([^]*?context\.watch)/g, '');

    // Fix undefined context
    // Find all Widget _buildXYZ() that use context. inside them, and change to Widget _buildXYZ(BuildContext context)
    // And also update the calls to _buildXYZ() -> _buildXYZ(context)
    
    // First, find all such functions
    let funcRegex = /Widget\s+(_[a-zA-Z0-9_]+)\s*\(\s*\)\s*\{([^}]*context\.[^]*?)\}/g;
    let match;
    let funcsToUpdate = [];
    while ((match = funcRegex.exec(content)) !== null) {
        funcsToUpdate.push(match[1]);
    }
    
    if (funcsToUpdate.length > 0) {
        funcsToUpdate.forEach(func => {
            // Update definition
            let defRegex = new RegExp('Widget\\s+' + func + '\\s*\\(\\s*\\)', 'g');
            content = content.replace(defRegex, 'Widget ' + func + '(BuildContext context)');
            // Update calls
            let callRegex = new RegExp(func + '\\s*\\(\\s*\\)', 'g');
            content = content.replace(callRegex, func + '(context)');
        });
    }

    if (content !== original) {
        fs.writeFileSync(filePath, content);
        console.log('Fixed:', file);
    }
});
