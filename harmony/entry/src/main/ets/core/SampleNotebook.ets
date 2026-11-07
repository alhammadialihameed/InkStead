// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';

// The sample notebook "Welcome to Inkstead" (UI-15 step 5, Q-UI-14): four short pages with
// handwriting and text in the app language, made by tools/sample/generate.py as the plain files of
// a notebook (rawfile/sample/<lang>.json). It goes into a new library before the core opens the
// folder for the first time, so the core finds it like any notebook on disk. An existing folder
// never gets it.

/** Stands for every id in the bundled files; each copy gets its own. */
export const SAMPLE_PLACEHOLDER = 'SAMPLEID';
const SAMPLE_LANGUAGES: string[] = ['en', 'nl', 'ar'];
const DIGITS = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

interface SampleBundle {
  format: string;
  folder: string;
  files: Record<string, string>;
}

/** One file of the sample, with the placeholder already replaced. */
export class SampleFile {
  name: string;
  text: string;

  constructor(name: string, text: string) {
    this.name = name;
    this.text = text;
  }
}

/** The sample's folder name and files with `id` for the placeholder; undefined for a bad bundle. */
export function sampleFiles(json: string, id: string): SampleFile[] | undefined {
  try {
    const sample = JSON.parse(json) as SampleBundle;
    if (sample.format !== 'inkstead-sample') {
      return undefined;
    }
    const out: SampleFile[] = [new SampleFile(sample.folder, '')];
    Object.keys(sample.files).forEach((name: string) => {
      out.push(new SampleFile(name.split(SAMPLE_PLACEHOLDER).join(id), sample.files[name].split(SAMPLE_PLACEHOLDER).join(id)));
    });
    return out;
  } catch (e) {
    return undefined;
  }
}

/** The bundle language for a language tag such as "nl-NL"; English when there is none. */
export function sampleLanguage(tag: string): string {
  const lang = tag.split('-')[0].toLowerCase();
  return SAMPLE_LANGUAGES.indexOf(lang) >= 0 ? lang : 'en';
}

/** Sixteen characters of Crockford base 32, as in the ids the core makes. */
export function freshSampleId(): string {
  let id = '';
  for (let i = 0; i < 16; i++) {
    id += DIGITS.charAt(Math.floor(Math.random() * DIGITS.length));
  }
  return id;
}

/** True when `root` has never held a library: no `.inkstead` folder and nothing but hidden files. */
export function isNewLibrary(names: string[]): boolean {
  return names.every((n: string) => n.startsWith('.') && n !== '.inkstead');
}

/**
 * The bundled sample for `languageTag` as the `inkstead-sample` JSON the core's
 * `addSampleNotebook` takes ("Add the Welcome notebook again", flow 8); undefined when it is
 * missing or not a sample.
 */
export function sampleJson(context: common.Context, languageTag: string): string | undefined {
  try {
    const bytes = context.resourceManager.getRawFileContentSync(`sample/${sampleLanguage(languageTag)}.json`);
    const json = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
    return isSampleJson(json) ? json : undefined;
  } catch (e) {
    return undefined;
  }
}

/** True for the text of an `inkstead-sample` bundle. */
export function isSampleJson(json: string): boolean {
  try {
    return (JSON.parse(json) as SampleBundle).format === 'inkstead-sample';
  } catch (e) {
    return false;
  }
}

/** Writes the sample into `root` when it is a new library; returns the folder name or ''. */
export function installSampleNotebook(context: common.Context, root: string, languageTag: string): string {
  try {
    if (!fs.accessSync(root)) {
      fs.mkdirSync(root, true);
    }
    if (!isNewLibrary(fs.listFileSync(root))) {
      return '';
    }
    const bytes = context.resourceManager.getRawFileContentSync(`sample/${sampleLanguage(languageTag)}.json`);
    const json = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
    const files = sampleFiles(json, freshSampleId());
    if (files === undefined) {
      return '';
    }
    const folder = `${root}/${files[0].name}`;
    fs.mkdirSync(folder, true);
    for (let i = 1; i < files.length; i++) {
      const f = fs.openSync(`${folder}/${files[i].name}`, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(f.fd, files[i].text);
      } finally {
        fs.closeSync(f);
      }
    }
    return files[0].name;
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'sample notebook: %{public}s', JSON.stringify(e));
    return '';
  }
}
