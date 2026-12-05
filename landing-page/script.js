const menuButton = document.querySelector('.menu-toggle');
const siteNav = document.querySelector('#site-nav');

menuButton?.addEventListener('click', () => {
  const isOpen = menuButton.getAttribute('aria-expanded') === 'true';
  menuButton.setAttribute('aria-expanded', String(!isOpen));
  menuButton.setAttribute('aria-label', isOpen ? 'Open navigation' : 'Close navigation');
  siteNav?.classList.toggle('is-open', !isOpen);
});

siteNav?.querySelectorAll('a').forEach((link) => {
  link.addEventListener('click', () => {
    menuButton?.setAttribute('aria-expanded', 'false');
    menuButton?.setAttribute('aria-label', 'Open navigation');
    siteNav.classList.remove('is-open');
  });
});

const selectClip = document.querySelector('#select-clip');
const modeAsk = document.querySelector('#mode-ask');
const modeEdit = document.querySelector('#mode-edit');
const requestGain = document.querySelector('#request-gain');
const promptHint = document.querySelector('#prompt-hint');
const transcript = document.querySelector('#mentor-transcript');
const planCard = document.querySelector('#plan-card');
const applyButton = document.querySelector('#apply-change');
const discardButton = document.querySelector('#discard-change');
const undoRow = document.querySelector('#undo-row');
const undoButton = document.querySelector('#undo-change');
const resetButton = document.querySelector('#reset-demo');
const demoStatus = document.querySelector('#demo-status');
const clipGain = document.querySelector('#clip-gain');
const beforeGain = document.querySelector('#before-gain');

let clipSelected = false;
let editMode = false;
let proposalVisible = false;
let changeApplied = false;
let previousGain = '0.0 dB';

function updateDemo() {
  selectClip?.setAttribute('aria-pressed', String(clipSelected));
  selectClip?.setAttribute('aria-label', `Select the Morning Walk audio clip${clipSelected ? ', currently selected' : ', currently at ' + clipGain.textContent}`);
  modeAsk?.setAttribute('aria-pressed', String(!editMode));
  modeEdit?.setAttribute('aria-pressed', String(editMode));
  modeAsk.disabled = !clipSelected || proposalVisible || changeApplied;
  modeEdit.disabled = !clipSelected || proposalVisible || changeApplied;
  requestGain.disabled = !clipSelected || !editMode || proposalVisible || changeApplied;
  applyButton.disabled = !proposalVisible || changeApplied;
  discardButton.disabled = !proposalVisible || changeApplied;
  planCard.hidden = !proposalVisible;
  undoRow.hidden = !changeApplied;
  clipGain.textContent = changeApplied ? '−3.0 dB' : previousGain;
  beforeGain.textContent = previousGain;

  if (!clipSelected) {
    demoStatus.textContent = 'Select the audio clip to begin';
    promptHint.textContent = 'Select the audio clip to enable this example.';
  } else if (!editMode && !proposalVisible && !changeApplied) {
    demoStatus.textContent = 'Clip selected · choose Edit';
    promptHint.textContent = 'Switch to Edit to prepare a reviewable change.';
  } else if (editMode && !proposalVisible && !changeApplied) {
    demoStatus.textContent = 'Edit mode · request a focused change';
    promptHint.textContent = 'This reconstruction uses a fixed, verified example.';
  } else if (proposalVisible) {
    demoStatus.textContent = 'Proposal ready · review before applying';
    promptHint.textContent = 'One change, scoped to the selected clip.';
  } else if (changeApplied) {
    demoStatus.textContent = 'Applied · use Undo to restore the previous value';
    promptHint.textContent = 'The timeline state changed in this interactive demo.';
  }
}

selectClip?.addEventListener('click', () => {
  if (changeApplied) return;
  clipSelected = !clipSelected;
  editMode = false;
  proposalVisible = false;
  transcript.innerHTML = clipSelected
    ? '<div class="message-bubble user">Selected Morning Walk audio.<small>Selected clip context</small></div><div class="message-bubble">A focused change can be prepared for this clip. Switch to Edit to continue.<small>No project has been changed.</small></div>'
    : '<div class="mentor-empty"><span class="empty-orbit" aria-hidden="true">✳</span><p>Choose a clip, then ask Mentor to prepare one focused change.</p><small>Your timeline stays as it is until you apply a proposal.</small></div>';
  updateDemo();
});

modeAsk?.addEventListener('click', () => {
  if (!clipSelected || proposalVisible || changeApplied) return;
  editMode = false;
  transcript.innerHTML = '<div class="message-bubble user">Can you help me with this clip?<small>Ask mode · guidance only</small></div><div class="message-bubble">Ask is for focused guidance. This example continues in Edit so you can review a timeline change.<small>Advice does not change the timeline.</small></div>';
  updateDemo();
});

modeEdit?.addEventListener('click', () => {
  if (!clipSelected || proposalVisible || changeApplied) return;
  editMode = true;
  transcript.innerHTML = '<div class="message-bubble">Edit mode is ready for a scoped request. The proposal will be shown for review before anything is applied.<small>Selected clip · linked audio</small></div>';
  updateDemo();
});

requestGain?.addEventListener('click', () => {
  if (!clipSelected || !editMode || changeApplied) return;
  proposalVisible = true;
  transcript.innerHTML = '<div class="message-bubble user">Set the selected clip audio gain to −3 dB.<small>Edit request</small></div><div class="message-bubble">I prepared one audio-gain change for Morning Walk. Review the value before applying.<small>Picture and duration are unchanged.</small></div>';
  updateDemo();
  applyButton.focus();
});

applyButton?.addEventListener('click', () => {
  if (!proposalVisible || changeApplied) return;
  proposalVisible = false;
  changeApplied = true;
  transcript.insertAdjacentHTML('beforeend', '<div class="message-bubble">Applied. This change is one undoable edit.<small>Mentor is a reconstruction; no project was changed.</small></div>');
  updateDemo();
  undoButton.focus();
});

discardButton?.addEventListener('click', () => {
  if (!proposalVisible) return;
  proposalVisible = false;
  transcript.insertAdjacentHTML('beforeend', '<div class="message-bubble">Proposal discarded. The clip is unchanged.<small>You can request another example.</small></div>');
  updateDemo();
  requestGain.focus();
});

undoButton?.addEventListener('click', () => {
  if (!changeApplied) return;
  changeApplied = false;
  proposalVisible = false;
  editMode = true;
  transcript.insertAdjacentHTML('beforeend', '<div class="message-bubble">Undone. The clip is back at its previous gain.<small>No project was changed.</small></div>');
  updateDemo();
  requestGain.focus();
});

resetButton?.addEventListener('click', () => {
  clipSelected = false;
  editMode = false;
  proposalVisible = false;
  changeApplied = false;
  previousGain = '0.0 dB';
  transcript.innerHTML = '<div class="mentor-empty"><span class="empty-orbit" aria-hidden="true">✳</span><p>Choose a clip, then ask Mentor to prepare one focused change.</p><small>Your timeline stays as it is until you apply a proposal.</small></div>';
  updateDemo();
  selectClip.focus();
});

updateDemo();
