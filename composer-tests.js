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
  // Simulate a later status message from the same frame. Its initial game hint
  // has already exercised real file loading and postMessage in Chrome.
  detect({source:frame.contentWindow,data:{preset:'poe2',stamp:Date.now(),height:220}});
  detect({source:frame.contentWindow,data:{preset:'private.exe',stamp:Date.now()}});
  check(!detected && $('description').value === 'Keep edits', 'safe refresh');
  let copied = '';
  Object.defineProperty(navigator,'clipboard',{value:{writeText:async text=>{copied=text;}}});
  await $('both').onclick();
  check(copied === $('title').value+'\n\nKeep edits','copy');
  navigator.clipboard.writeText = async () => {throw Error('denied');};
  await $('copyDescription').onclick();
  check($('description').selectionEnd === 10 && $('info').textContent.includes('Ctrl+C'), 'fallback');
  document.body.textContent = 'COMPOSER_PASS';
})().catch(error => { document.body.textContent='FAIL '+error.message; });
