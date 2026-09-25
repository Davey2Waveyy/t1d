import { AbsoluteFill, Html5Audio, Sequence, staticFile } from 'remotion';
import timeline from './timeline.json';
import { C } from './theme.js';
import { HeroScene, HookScene, LogoScene } from './scenes/Opening.jsx';
import { GridScene, LogScene, MealsScene, TrendsScene } from './scenes/Features.jsx';
import { AgentScene, EndScene, SafetyScene } from './scenes/Closing.jsx';
import { Scene } from './primitives.jsx';

const S = timeline.scenes;

const scenes = [
  ['hook', HookScene, false],
  ['logo', LogoScene, false],
  ['hero', HeroScene, true],
  ['log', LogScene, true],
  ['trends', TrendsScene, true],
  ['meals', MealsScene, true],
  ['grid', GridScene, true],
  ['agent', AgentScene, true],
  ['safety', SafetyScene, true],
  ['end', EndScene, false],
];

export default function BetaTraceLaunch() {
  return (
    <AbsoluteFill style={{ background: C.bg }}>
      {scenes.map(([key, Component, wrap]) => {
        const [from, duration] = S[key];
        return (
          <Sequence key={key} from={from} durationInFrames={duration} name={key}>
            {wrap ? (
              <Scene duration={duration}>
                <Component />
              </Scene>
            ) : (
              <Component />
            )}
          </Sequence>
        );
      })}
      <Html5Audio src={staticFile('launch/soundtrack.wav')} />
    </AbsoluteFill>
  );
}
