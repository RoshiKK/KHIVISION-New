/**
 * fix_const.js
 * 
 * Removes `const` keywords from any widget expression that contains
 * a `.tr(` call (because method calls can't be in const expressions).
 * 
 * Strategy: bracket-depth tracking. When we see `const `, we record
 * the position and track bracket depth. If we find `.tr(` before the
 * bracket closes, we remove that `const`.
 */

const fs = require('fs');
const path = require('path');

const SCREENS_DIR = path.join(__dirname, 'lib', 'screens');

function getAllDartFiles(dir) {
  let results = [];
  const list = fs.readdirSync(dir);
  for (const file of list) {
    const fullPath = path.join(dir, file);
    const stat = fs.statSync(fullPath);
    if (stat.isDirectory()) {
      results = results.concat(getAllDartFiles(fullPath));
    } else if (file.endsWith('.dart')) {
      results.push(fullPath);
    }
  }
  return results;
}

/**
 * Remove `const` keywords whose bracketed scope contains `.tr(`.
 * Uses a character-by-character scan with bracket depth tracking.
 */
function fixConst(content) {
  // We'll collect positions of `const ` that need removal
  const constPositions = []; // {start, end} of the word 'const '

  // Find all `const ` occurrences
  const constRegex = /\bconst\s+/g;
  let match;
  while ((match = constRegex.exec(content)) !== null) {
    constPositions.push({ start: match.index, end: match.index + match[0].length, len: match[0].length });
  }

  // For each `const `, scan forward to see if a `.tr(` appears
  // within the same bracket scope
  const toRemove = new Set();

  for (const pos of constPositions) {
    // Start scanning from end of `const `
    let i = pos.end;
    let depth = 0;
    let foundTr = false;
    let foundOpenBracket = false;

    while (i < content.length) {
      const ch = content[i];

      if (ch === '(' || ch === '[' || ch === '{') {
        depth++;
        foundOpenBracket = true;
      } else if (ch === ')' || ch === ']' || ch === '}') {
        if (depth === 0) break; // closed before opening — unusual, stop
        depth--;
        if (depth === 0 && foundOpenBracket) {
          // We've closed the entire const expression
          break;
        }
      } else if (ch === ';' && depth === 0) {
        // End of statement
        break;
      }

      // Check for `.tr(`
      if (content.slice(i, i + 4) === '.tr(') {
        foundTr = true;
        break;
      }

      // Skip string literals to avoid false positives
      if (ch === "'" || ch === '"') {
        const quote = ch;
        i++;
        while (i < content.length && content[i] !== quote) {
          if (content[i] === '\\') i++; // skip escape
          i++;
        }
      }

      i++;
    }

    if (foundTr) {
      toRemove.add(pos.start);
    }
  }

  // Now rebuild the string with those `const ` removed
  if (toRemove.size === 0) return content;

  let result = '';
  let lastIdx = 0;

  // Sort positions in order
  const sortedPositions = constPositions
    .filter(p => toRemove.has(p.start))
    .sort((a, b) => a.start - b.start);

  for (const pos of sortedPositions) {
    result += content.slice(lastIdx, pos.start);
    // Skip the `const ` (replace with empty string)
    lastIdx = pos.end;
  }
  result += content.slice(lastIdx);

  return result;
}

function main() {
  console.log('🔧 Fixing const_eval_method_invocation errors...');

  const files = getAllDartFiles(SCREENS_DIR);
  let fixed = 0;

  for (const filePath of files) {
    const relPath = path.relative(__dirname, filePath);
    const original = fs.readFileSync(filePath, 'utf8');

    // Run multiple passes until stable (nested const expressions)
    let current = original;
    let passes = 0;
    while (passes < 5) {
      const next = fixConst(current);
      if (next === current) break;
      current = next;
      passes++;
    }

    if (current !== original) {
      fs.writeFileSync(filePath, current, 'utf8');
      console.log(`✅ Fixed: ${relPath} (${passes} pass${passes > 1 ? 'es' : ''})`);
      fixed++;
    } else {
      console.log(`⏭️  Skipped: ${relPath}`);
    }
  }

  console.log(`\n🎉 Done! Fixed ${fixed}/${files.length} files.`);
}

main();
