import asyncio
import logging
from typing import Callable

from dbus_next.aio import MessageBus
from dbus_next import BusType


class SleepHandler:
    """
    Detects PrepareForSleep signals from systemd-logind.

    When the system is about to suspend (PrepareForSleep(true)),
    the on_sleep_callback is called to allow for clean shutdown.
    """

    log: logging.Logger

    def __init__(self, on_sleep_callback: Callable[[], None], log_level: int = logging.INFO):
        self.on_sleep_callback = on_sleep_callback
        self._bus = None
        self._stopping = False
        self.setup_logger(log_level)

    def setup_logger(self, log_level: int):
        self.log = logging.getLogger('SleepHandler')
        self.log.setLevel(log_level)

    async def start(self):
        """
        Connect to the system bus and subscribe to PrepareForSleep signal.
        """
        try:
            self._bus = await MessageBus(bus_type=BusType.SYSTEM).connect()
            self.log.debug('Connected to system D-Bus.')

            # Get the login1 Manager interface
            introspection = await self._bus.introspect(
                'org.freedesktop.login1',
                '/org/freedesktop/login1'
            )
            proxy = self._bus.get_proxy_object(
                'org.freedesktop.login1',
                '/org/freedesktop/login1',
                introspection
            )
            manager = proxy.get_interface('org.freedesktop.login1.Manager')

            # Subscribe to PrepareForSleep signal
            manager.on_prepare_for_sleep(self._on_prepare_for_sleep)
            self.log.info('Subscribed to PrepareForSleep signal.')

            # Keep running until stopped
            while not self._stopping:
                await asyncio.sleep(1)

        except Exception as e:
            self.log.warning(f'Failed to connect to system D-Bus for sleep detection: {e}')
            self.log.warning('Sleep/resume detection will not be available.')
            # Keep the task alive but inactive
            while not self._stopping:
                await asyncio.sleep(10)

    def _on_prepare_for_sleep(self, going_to_sleep: bool):
        """
        Called when PrepareForSleep signal is received.

        Args:
            going_to_sleep: True if going to sleep, False if waking up.
        """
        if going_to_sleep:
            self.log.info('System is preparing to sleep, initiating shutdown.')
            self.on_sleep_callback()
        else:
            self.log.debug('System has resumed from sleep.')

    def stop(self):
        """
        Stop the sleep handler.
        """
        if self._stopping:
            return
        self._stopping = True
        self.log.debug('Sleep handler stopped.')
