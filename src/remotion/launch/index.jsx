import { Composition, registerRoot } from 'remotion';
import BetaTraceLaunch from './BetaTraceLaunch.jsx';
import timeline from './timeline.json';

function LaunchRoot() {
  return (
    <Composition
      id="BetaTraceLaunch"
      component={BetaTraceLaunch}
      durationInFrames={timeline.durationInFrames}
      fps={timeline.fps}
      width={1920}
      height={1080}
    />
  );
}

registerRoot(LaunchRoot);
