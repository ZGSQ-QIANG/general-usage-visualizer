const fs = require('node:fs');
const path = require('node:path');

const choices = {
  skin: ['cat', 'dog'], period: ['short', 'week'], percentStyle: ['remaining', 'used', 'both'],
  timeStyle: ['countdown', 'deadline', 'both'], quotaRail: ['independent', 'existing', 'auto'],
  sessions: [true, false],
};

class Preferences {
  constructor(folder) {
    this.file = path.join(folder, 'preferences.json');
    this.values = {};
    try {
      const data = JSON.parse(fs.readFileSync(this.file, 'utf8'));
      for (const [key, options] of Object.entries(choices)) {
        if (options.includes(data?.[key])) this.values[key] = data[key];
      }
    } catch (error) {
      if (error.code !== 'ENOENT' && !(error instanceof SyntaxError)) throw error;
    }
  }

  set(key, value) {
    if (!Object.hasOwn(choices, key) || !choices[key].includes(value) || this.values[key] === value) return false;
    fs.mkdirSync(path.dirname(this.file), { recursive: true });
    const next = { ...this.values, [key]: value };
    fs.writeFileSync(`${this.file}.tmp`, JSON.stringify(next));
    fs.renameSync(`${this.file}.tmp`, this.file);
    this.values = next;
    return true;
  }
}

module.exports = { Preferences };
