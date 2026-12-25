const fs = require('node:fs');
const vm = require('node:vm');

const context = {};
context.window = context;
context.wanakana = { toKatakana: value => value, toHiragana: value => value };
vm.createContext(context);

for (const file of [
	'html/local-resources/cdn.rawgit.com/danang.priabada/kanji-dict2.js',
	'html/js/kjwk-unihan.js',
	'html/js/kjwk-composition.js',
	'html/js/kjwk-radical-defs.js',
	'html/js/kjwk-ijidoukun.js',
	'html/js/kjwk-related.js',
	'html/js/kjwk-altforms.js',
	'html/js/kjwk-patch.js',
	'html/js/kjwk-cjk-strokes.js'
]) {
	vm.runInContext(fs.readFileSync(file, 'utf8'), context);
}

const logic = fs.readFileSync('html/js/kjwk-logic.js', 'utf8');
vm.runInContext(logic.slice(0, logic.indexOf('var browsedKanjiIndex')), context);

const normalize = value => String(value).replace(/[.-]/g, '').toLocaleLowerCase();
const officialRadicalForms = new Set();
for (const line of fs.readFileSync('raw/CJKRadicals-18.0.0.txt', 'utf8').split(/\r?\n/)) {
	const match = line.match(/^\s*(\d+)(\x27{0,3})\s*;\s*([0-9A-F]+)?\s*;\s*([0-9A-F]+)/);
	if (!match) continue;
	for (const hex of [match[3], match[4]].filter(Boolean)) officialRadicalForms.add(String.fromCodePoint(parseInt(hex, 16)));
}
const audit = {
	unicodeRecords: Object.keys(context.kanji_unihan).length,
	canonicalRadicalCount: context.radical_list.length - 1,
	invalidRadicalAssignments: Object.values(context.kanji_unihan).filter(entry => !(entry[0] >= 1 && entry[0] <= 214)).length,
	unverifiedRadicalDisplayForms: [],
	missingOfficialCanonicalForms: 0,
	missingOfficialPrimedForms: 0,
	missingRadicalFormDefinitions: context.radical_list.slice(1).flatMap(item => item.rad).filter(form => !context.kanji_defs[form]).length,
	unicodeVariantLinks: Object.values(context.kanji_unihan_variants).reduce((sum, variants) => sum + variants.length, 0),
	unresolvedUnicodeVariantTargets: 0,
	ijidoukunPairs: 0,
	ijidoukunReadingMismatches: 0,
	ijidoukunMeaningMismatches: 0,
	kankeijiUnresolvedCharacters: 0,
	kankeijiGroupsWithSharedDirectComponents: [],
	kankeijiReasonsContradictedByComponents: [],
	altformsWithoutDictionaryEntries: []
};

for (const line of fs.readFileSync('raw/CJKRadicals-18.0.0.txt', 'utf8').split(/\r?\n/)) {
	const match = line.match(/^\s*(\d+)(\x27{0,3})\s*;\s*([0-9A-F]+)?\s*;\s*([0-9A-F]+)/);
	if (!match) continue;
	const id = Number(match[1]);
	const ideograph = String.fromCodePoint(parseInt(match[4], 16));
	if (!match[2] && !context.radical_list[id].rad.includes(ideograph)) audit.missingOfficialCanonicalForms++;
	if (match[2]) {
		const forms = [match[3], match[4]].filter(Boolean).map(hex => String.fromCodePoint(parseInt(hex, 16)));
		for (const form of forms) if (!context.radical_list[id].rad.includes(form)) audit.missingOfficialPrimedForms++;
	}
}

for (let id = 1; id < context.radical_list.length; id++) {
	for (const form of context.radical_list[id].rad) {
		const point = form.codePointAt(0);
		const unicodeRadicalGlyph = (point >= 0x2e80 && point <= 0x2eff) || (point >= 0x2f00 && point <= 0x2fdf);
		const assignedByUnihan = context.kanji_unihan[form] && Number(context.kanji_unihan[form][0]) === id;
		const isUnicodeVariant = (context.kanji_unihan_variants[form] || []).some(([target]) => context.radical_list[id].rad.includes(target));
		const knownJapaneseShape = (id === 12 && form === 'ハ') || (id === 130 && form === '月');
		if (!unicodeRadicalGlyph && !assignedByUnihan && !isUnicodeVariant && !knownJapaneseShape && !officialRadicalForms.has(form)) {
			audit.unverifiedRadicalDisplayForms.push({ radical: id, form });
		}
	}
}

for (const variants of Object.values(context.kanji_unihan_variants)) {
	for (const [kanji] of variants) {
		if (!context.kanji_defs[kanji]) audit.unresolvedUnicodeVariantTargets++;
	}
}

for (const group of context.ijidoukun) {
	audit.ijidoukunPairs += group.kanji.length;
	for (const kanji of group.kanji) {
		const entry = context.kanji_defs[kanji] || {};
		if (!group.readings.some(reading => (entry.kun_readings || []).some(value => normalize(value) === normalize(reading)))) {
			audit.ijidoukunReadingMismatches++;
		}
		if (!group.meanings.some(meaning => (entry.meanings || []).some(value => {
			const left = String(value).toLocaleLowerCase();
			const right = meaning.toLocaleLowerCase();
			return left.includes(right) || right.includes(left);
		}))) {
			audit.ijidoukunMeaningMismatches++;
		}
	}
}

for (const [index, group] of context.kankeiji.entries()) {
	if (group.kanji.some(kanji => !context.kanji_defs[kanji])) audit.kankeijiUnresolvedCharacters++;
	const componentSets = group.kanji.map(kanji => new Set(context.kanji_parts[kanji] || []));
	const common = [...componentSets[0]].filter(component => componentSets.every(set => set.has(component)));
	if (common.length) {
		audit.kankeijiGroupsWithSharedDirectComponents.push({ index, kanji: group.kanji, common });
		if (/no single common component/i.test(group.reason)) {
			audit.kankeijiReasonsContradictedByComponents.push({ index, kanji: group.kanji, common });
		}
	}
}

for (const [main, variants] of Object.entries(context.altforms)) {
	for (const kanji of Object.keys(variants)) {
		if (!context.kanji_defs[main] || !context.kanji_defs[kanji]) audit.altformsWithoutDictionaryEntries.push([main, kanji]);
	}
}

console.log(JSON.stringify(audit, null, 2));
