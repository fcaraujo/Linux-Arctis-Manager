import asyncio
import json
import logging
import os
import re
import subprocess
from pathlib import Path

DEV_PA_NODES = {
    'game': 'Arctis_Game',
    'chat': 'Arctis_Chat'
}


class AppRouter:
    """
    Routes application audio to specific PulseAudio sinks based on configuration.

    Configuration is stored in ~/.config/arctis_manager/app_routing.json
    """

    CONFIG_DIR = os.path.expanduser('~/.config/arctis_manager')
    CONFIG_FILE = 'app_routing.json'

    log: logging.Logger

    def __init__(self, log_level: int = logging.INFO):
        self._routes = {}  # {"discord": "chat", "Discord": "chat"}
        self._default_sink = "game"
        self._stopping = False
        self._subscribe_process = None
        self.setup_logger(log_level)
        self._load_config()

    def setup_logger(self, log_level: int):
        self.log = logging.getLogger('AppRouter')
        self.log.setLevel(log_level)

    def _get_config_path(self) -> Path:
        return Path(self.CONFIG_DIR) / self.CONFIG_FILE

    def _load_config(self):
        """Load routing configuration from file, creating default if not exists."""
        config_path = self._get_config_path()

        if not config_path.exists():
            self._create_default_config()

        try:
            with open(config_path, 'r') as f:
                config = json.load(f)
                self._routes = config.get('routes', {})
                self._default_sink = config.get('default_sink', 'game')
                self.log.info(f'Loaded {len(self._routes)} routing rules.')
        except Exception as e:
            self.log.error(f'Failed to load config: {e}')
            self._routes = {'discord': 'chat', 'Discord': 'chat'}
            self._default_sink = 'game'

    def _create_default_config(self):
        """Create the default configuration file."""
        config_path = self._get_config_path()

        # Ensure config directory exists
        os.makedirs(self.CONFIG_DIR, exist_ok=True)

        default_config = {
            'version': 1,
            'routes': {
                'discord': 'chat',
                'Discord': 'chat'
            },
            'default_sink': 'game'
        }

        try:
            with open(config_path, 'w') as f:
                json.dump(default_config, f, indent=2)
            self.log.info(f'Created default config at {config_path}')
        except Exception as e:
            self.log.error(f'Failed to create default config: {e}')

    def get_target_sink(self, app_name: str) -> str:
        """
        Get the target sink for an application based on routing rules.

        Args:
            app_name: The name of the application.

        Returns:
            The sink name (e.g., 'Arctis_Chat' or 'Arctis_Game').
        """
        app_name_lower = app_name.lower()

        for pattern, sink_type in self._routes.items():
            if pattern.lower() in app_name_lower:
                return DEV_PA_NODES.get(sink_type, DEV_PA_NODES['game'])

        return DEV_PA_NODES.get(self._default_sink, DEV_PA_NODES['game'])

    async def start(self):
        """Start monitoring and routing audio applications."""
        self.log.info('Starting app router.')

        # Do initial scan of existing sink-inputs
        await self._scan_and_route_existing()

        # Monitor for new sink-inputs
        await self._monitor_sink_inputs()

    async def _scan_and_route_existing(self):
        """Scan existing sink-inputs and apply routing rules."""
        try:
            result = await asyncio.to_thread(
                subprocess.run,
                ['pactl', 'list', 'sink-inputs'],
                capture_output=True,
                text=True
            )

            if result.returncode != 0:
                self.log.error(f'Failed to list sink-inputs: {result.stderr}')
                return

            await self._process_sink_inputs_output(result.stdout)

        except Exception as e:
            self.log.error(f'Failed to scan existing sink-inputs: {e}')

    async def _process_sink_inputs_output(self, output: str):
        """Parse pactl list sink-inputs output and apply routing."""
        current_input_id = None
        current_sink = None
        current_app_name = None

        for line in output.split('\n'):
            line = line.strip()

            # Match "Sink Input #123"
            match = re.match(r'Sink Input #(\d+)', line)
            if match:
                # Process previous input if we have one
                if current_input_id and current_app_name:
                    await self._route_if_needed(current_input_id, current_sink, current_app_name)

                current_input_id = match.group(1)
                current_sink = None
                current_app_name = None
                continue

            # Match "Sink: 123" or "Sink: sink_name"
            if line.startswith('Sink:'):
                current_sink = line.split(':', 1)[1].strip()

            # Match "application.name = "Discord""
            match = re.match(r'application\.name\s*=\s*"(.+)"', line)
            if match:
                current_app_name = match.group(1)

        # Process the last input
        if current_input_id and current_app_name:
            await self._route_if_needed(current_input_id, current_sink, current_app_name)

    async def _route_if_needed(self, sink_input_id: str, current_sink: str, app_name: str):
        """
        Route a sink-input to the correct sink if needed.

        Args:
            sink_input_id: The PulseAudio sink-input ID.
            current_sink: The current sink name or ID.
            app_name: The application name.
        """
        target_sink = self.get_target_sink(app_name)

        # Check if already on the correct sink
        if current_sink and (current_sink == target_sink or target_sink in str(current_sink)):
            self.log.debug(f'"{app_name}" already on correct sink: {target_sink}')
            return

        self.log.info(f'Routing "{app_name}" (input {sink_input_id}) to {target_sink}')

        try:
            result = await asyncio.to_thread(
                subprocess.run,
                ['pactl', 'move-sink-input', sink_input_id, target_sink],
                capture_output=True,
                text=True
            )

            if result.returncode != 0:
                self.log.error(f'Failed to move sink-input: {result.stderr}')

        except Exception as e:
            self.log.error(f'Failed to route sink-input: {e}')

    async def _monitor_sink_inputs(self):
        """Monitor for new sink-inputs using pactl subscribe."""
        while not self._stopping:
            try:
                self._subscribe_process = await asyncio.create_subprocess_exec(
                    'pactl', 'subscribe',
                    stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.PIPE
                )

                self.log.debug('Started pactl subscribe.')

                while not self._stopping:
                    try:
                        line = await asyncio.wait_for(
                            self._subscribe_process.stdout.readline(),
                            timeout=1.0
                        )
                    except asyncio.TimeoutError:
                        continue

                    if not line:
                        break

                    line = line.decode('utf-8').strip()

                    # Look for new sink-input events
                    # Format: "Event 'new' on sink-input #123"
                    if "'new'" in line and 'sink-input' in line:
                        # Small delay to let PulseAudio finish setting up the stream
                        await asyncio.sleep(0.2)
                        await self._scan_and_route_existing()

            except asyncio.CancelledError:
                break
            except Exception as e:
                if not self._stopping:
                    self.log.error(f'Error in sink-input monitor: {e}')
                    await asyncio.sleep(1)

            finally:
                if self._subscribe_process:
                    try:
                        self._subscribe_process.terminate()
                        await self._subscribe_process.wait()
                    except Exception:
                        pass
                    self._subscribe_process = None

    def stop(self):
        """Stop the app router."""
        if self._stopping:
            return
        self._stopping = True

        if self._subscribe_process:
            try:
                self._subscribe_process.terminate()
            except Exception:
                pass

        self.log.debug('App router stopped.')
