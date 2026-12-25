export function defaultFilters(overrides = {}) {
  return { subject:'all', status:'all', unit:'', search:'', source:'official', year:'all', examType:'all', ...overrides };
}

export function filterQuestions(pool, filters, state) {
  const search = (filters.search || '').trim().toLocaleLowerCase();
  return pool.filter(q =>
    (filters.subject === 'all' || q.subjectId === filters.subject) &&
    (!filters.unit || q.unit === filters.unit) &&
    (filters.source === 'all' || q.kind === filters.source) &&
    (filters.year === 'all' || String(q.year) === filters.year) &&
    (filters.examType === 'all' || q.examType === filters.examType) &&
    (!search || `${q.prompt} ${q.text || ''} ${q.unit} ${q.examName || ''} ${q.year || ''} ${q.options.join(' ')}`.toLocaleLowerCase().includes(search)) &&
    (filters.status === 'all' ||
      filters.status === 'new' && !state.progress[q.id] ||
      filters.status === 'wrong' && state.progress[q.id]?.correct === false ||
      filters.status === 'bookmarked' && state.bookmarks.includes(q.id))
  );
}
