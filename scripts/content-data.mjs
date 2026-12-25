import {readFile} from 'node:fs/promises';
const root=new URL('../',import.meta.url);
export async function curriculumSource(){
  return {catalog:JSON.parse(await readFile(new URL('data/curriculum.json',root))),rules:JSON.parse(await readFile(new URL('data/exam-rules.json',root)))};
}
export function curriculumModule({catalog,rules}){
  return '// Generated from data/curriculum.json and data/exam-rules.json.\n'+
    'export const curriculum='+JSON.stringify(catalog)+';\nexport const examRules='+JSON.stringify(rules)+';\n'+
    'export const EXAM_NOTICE=curriculum.examNotice;\nexport const SUBJECTS=curriculum.subjects;\nexport const TRACKS=curriculum.tracks;\nexport const UNITS=curriculum.units;\nexport const exams=curriculum.exams;\nexport const otherSubjects=SUBJECTS.slice(4);\nexport const otherTracks=TRACKS.slice(1);\n';
}
