'use strict';

const starters = [
  { id: 'moss', name: '糯糯龟', type: '纸', description: '薄荷纸壳厚实，缩身像糯团。', hp: 21, force: 1, move: '便签飞刃' },
  { id: 'ember', name: '绒绒蛾', type: '热', description: '暖橘翅膀绒绒的，拍起来很有劲。', hp: 17, force: 3, move: '焊火脉冲' },
  { id: 'tide', name: '泡泡鲵', type: '冷', description: '卷尾挂颗水珠，攻守都拿手。', hp: 19, force: 2, move: '冷凝回路' },
];

const stage = document.querySelector('#stage');
const controls = document.querySelector('#controls');
const subject = document.querySelector('#subject');
const attribute = document.querySelector('#attribute');
const description = document.querySelector('#description');
const detailAction = stage.querySelector('[data-action="detail"]');
const chooseAction = stage.querySelector('[data-action="choose"]');
const layoutOptions = [...document.querySelectorAll('[data-layout-option]')];
const candidates = [...stage.querySelectorAll('[data-index]')];
const visibleGroups = [...stage.querySelectorAll('[data-show]')];
const confirmOptions = [...stage.querySelector('.confirm-actions').querySelectorAll('button')];

const initialLayout = new URLSearchParams(location.search).get('layout');
const state = {
  layout: initialLayout === 'handset' ? 'handset' : 'wide',
  screen: 'choose',
  selected: 0,
  details: false,
  confirmChoice: 0,
};

function render() {
  const starter = starters[state.selected];
  Object.assign(stage.dataset, {
    layout: state.layout,
    screen: state.screen,
    starter: starter.id,
    details: String(state.details),
  });

  layoutOptions.forEach((button) => button.setAttribute('aria-pressed', button.dataset.layoutOption === state.layout));
  candidates.forEach((button, index) => button.setAttribute('aria-pressed', index === state.selected));
  visibleGroups.forEach((group) => { group.hidden = !group.dataset.show.split(' ').includes(state.screen); });
  confirmOptions.forEach((button, index) => { button.dataset.current = String(index === state.confirmChoice); });
  document.querySelector('#page-number').textContent = state.selected + 1;
  controls.textContent = state.layout === 'wide'
    ? '← / → 或 4 / 6 切换　·　Enter / 5 确定　·　Esc 返回　·　X 详情'
    : '↑ / ↓ 或 2 / 8 切换　·　Enter / 5 确定　·　Esc 返回　·　X 详情';

  const choosing = state.screen === 'choose';
  detailAction.setAttribute('aria-pressed', String(state.details));
  detailAction.textContent = state.details ? '收起详情' : '详情';
  chooseAction.textContent = state.layout === 'wide' ? '选为搭档' : '确定';
  attribute.hidden = !choosing;
  attribute.textContent = `${starter.type}属性`;

  if (choosing) {
    subject.textContent = starter.name;
    description.textContent = state.details
      ? `体力 ${starter.hp} · 攻击 ${starter.force} · ${starter.move}`
      : starter.description;
  } else if (state.screen === 'confirm') {
    subject.textContent = `选${starter.name}当搭档？`;
    description.textContent = '罗德交来的外测，下一站去归档村。';
  } else if (state.screen === 'picked') {
    subject.textContent = `${starter.name}加入队伍`;
    description.textContent = '接下来去归档村的广场找菈雅。';
  } else {
    subject.textContent = '回到工作室';
    description.textContent = '你可以等准备好了，再来挑选搭档。';
  }
}

function move(step) {
  if (state.screen === 'choose') {
    state.selected = (state.selected + step + starters.length) % starters.length;
    render();
    stage.focus({ preventScroll: true });
  } else if (state.screen === 'confirm') {
    state.confirmChoice = 1 - state.confirmChoice;
    render();
    confirmOptions[state.confirmChoice].focus({ preventScroll: true });
  }
}

function changeScreen(screen) {
  const focusWasInsideStage = stage.contains(document.activeElement);
  state.screen = screen;
  render();
  if (focusWasInsideStage) {
    const action = { choose: 'choose', confirm: 'accept', picked: 'return', back: 'return' }[screen];
    stage.querySelector(`[data-action="${action}"]`).focus({ preventScroll: true });
  }
}

function act(action) {
  if (action === 'prev' || action === 'next') {
    move(action === 'prev' ? -1 : 1);
  } else if (action === 'choose' && state.screen === 'choose') {
    state.confirmChoice = 0;
    changeScreen('confirm');
  } else if (state.screen === 'confirm' && (action === 'accept' || action === 'cancel')) {
    changeScreen(action === 'accept' ? 'picked' : 'choose');
  } else if (action === 'detail' && state.screen === 'choose') {
    state.details = !state.details;
    render();
  } else if (action === 'back') {
    if (state.screen !== 'choose') {
      changeScreen('choose');
    } else if (state.details) {
      state.details = false;
      render();
    } else {
      changeScreen('back');
    }
  } else if (action === 'return') {
    state.details = false;
    changeScreen('choose');
  }
}

function activate() {
  if (state.screen === 'choose') act('choose');
  else if (state.screen === 'confirm') act(state.confirmChoice === 0 ? 'accept' : 'cancel');
  else act('return');
}

layoutOptions.forEach((button) => button.addEventListener('click', () => {
  state.layout = button.dataset.layoutOption;
  render();
}));

stage.addEventListener('click', (event) => {
  const button = event.target.closest('button');
  if (!button) return;
  if (button.dataset.index !== undefined && state.screen === 'choose') {
    state.selected = Number(button.dataset.index);
    render();
    stage.focus({ preventScroll: true });
  } else if (button.dataset.action) {
    act(button.dataset.action);
  }
});

document.addEventListener('keydown', (event) => {
  if (event.metaKey || event.ctrlKey || event.altKey) return;
  const key = event.key;
  const wide = state.layout === 'wide';
  const prev = wide ? ['ArrowLeft', '4'] : ['ArrowUp', '2'];
  const next = wide ? ['ArrowRight', '6'] : ['ArrowDown', '8'];
  if (prev.includes(key) || next.includes(key)) {
    event.preventDefault();
    move(prev.includes(key) ? -1 : 1);
    return;
  }
  if (event.repeat) {
    if (['Enter', '5', 'Escape', 'x', 'X'].includes(key)) event.preventDefault();
    return;
  }
  if (key === 'Enter' || key === '5') {
    event.preventDefault();
    const focusedButton = key === 'Enter' ? event.target.closest('button') : null;
    if (focusedButton) focusedButton.click();
    else activate();
  } else if (key === 'Escape') {
    event.preventDefault();
    act('back');
  } else if (key.toLowerCase() === 'x') {
    event.preventDefault();
    act('detail');
  }
});

let previousPad = {};

function readGamepad() {
  const pad = [...(navigator.getGamepads?.() ?? [])].find((gamepad) => gamepad?.connected);
  const wide = state.layout === 'wide';
  if (pad) {
    const axis = pad.axes[wide ? 0 : 1] ?? 0;
    const padInput = {
      prev: Boolean(pad.buttons[wide ? 14 : 12]?.pressed || axis < -0.56),
      next: Boolean(pad.buttons[wide ? 15 : 13]?.pressed || axis > 0.56),
      accept: Boolean(pad.buttons[0]?.pressed),
      back: Boolean(pad.buttons[1]?.pressed),
      detail: Boolean(pad.buttons[2]?.pressed),
    };
    for (const action of Object.keys(padInput)) {
      if (padInput[action] && !previousPad[action]) {
        if (action === 'accept') activate();
        else act(action);
      }
    }
    previousPad = padInput;
  } else {
    previousPad = {};
  }
  requestAnimationFrame(readGamepad);
}

render();
requestAnimationFrame(readGamepad);
