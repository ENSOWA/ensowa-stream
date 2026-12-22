// Injected into an isolated, synthetic page by test_composer.py only.
(async () => {
  const check = (ok, label) => { if (!ok) throw Error(label); };
  check(choices.length >= 4, 'selector');
  check($('title').value === 'ENSOWA Stream - Path of Exile 2', 'known game');
  check($('description').value.includes('#PoE2'), 'tags');
  $('topic').value = 'Testing Ignite';
  $('topic').oninput();
  check($('title').value.endsWith(' | Testing Ignite'), 'topic');
  $('template').value = 'Build: {{topic}} <b>literal</b>';
  $('template').oninput();
  check($('description').value === 'Build: Testing Ignite <b>literal</b>', 'plain text');
  $('save').click();
  check(localStorage.getItem(storageKey('gaming')) === $('template').value, 'save');
  select('coding');
  select('gaming');
  check($('template').value.startsWith('Build:'), 'draft');
  $('description').value = 'Keep edits';
  $('description').oninput();
  const frame = $('monitor');
  const body = $('outputs'), cell = body.rows[0].cells[2];
  const y = $('topic').getBoundingClientRect().top;
  const send = (rate, preset) => detect({source:$('monitor').contentWindow,data:{
    stamp:Date.now(),clock:'12:00:05',label:'LIVE',duration:'00:00:35',preset,
    rows:[['youtube','sending',rate,'6.20','0']]}});
  refreshStatus();
  check(frame !== $('monitor') && getComputedStyle($('monitor')).visibility==='hidden','offscreen refresh');
  send('7.25','poe2');
  check(cell === body.rows[0].cells[2] && cell.textContent==='7.25','in-place update');
  const node = cell.firstChild;
  send('7.25','private.exe');
  check(node === cell.firstChild && y === $('topic').getBoundingClientRect().top,'no redraw or shift');
  check(!detected && $('description').value === 'Keep edits','safe refresh');
  checkAge(Date.now()+11000);
  check($('relay').classList.contains('stale'),'stale');
  send('6.30','poe2');
  check(!$('relay').classList.contains('stale') && cell.textContent==='6.30','recovery');
  let copied = '';
  Object.defineProperty(navigator,'clipboard',{value:{writeText:async text=>{copied=text;}}});
  await $('both').onclick();
  check(copied === $('title').value+'\n\nKeep edits','copy');
  navigator.clipboard.writeText = async () => {throw Error('denied');};
  await $('copyDescription').onclick();
  check($('description').selectionEnd === 10 && $('info').textContent.includes('Ctrl+C'), 'fallback');
  document.body.textContent = 'COMPOSER_PASS';
})().catch(error => { document.body.textContent='FAIL '+error.message; });
