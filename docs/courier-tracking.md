# Courier tracking

Tracking starts only when an owned assignment is `on_the_way` and the order has the same status. Flutter uses `geolocator` with an Android foreground notification, a 30-meter distance filter, a 25-second interval, and a client guard that avoids sending more often than every 20 seconds.

The backend validates latitude/longitude, timestamp freshness, assignment ownership, assignment status, and order status. The route has an existing throttle of 12 requests per minute. Older location timestamps are rejected, and a 409 causes the client to reload assignment state.

Tracking stops after the assignment leaves `on_the_way`, on logout, and when the dashboard is disposed. It is not started merely because the courier is online. GPS permission denial and disabled location service produce an actionable error state. Android background permission and foreground service behavior must still be verified on a real device.

The active delivery detail uses restaurant and customer coordinates from the order snapshot. If coordinates are absent, it shows an informative map fallback. External navigation opens Google Maps through `url_launcher`; it is not used as proof of delivery.

Physical Android verification of the foreground notification, lock-screen behavior, force-stop behavior, battery impact, and GPS provider loss remains pending until a USB-debuggable testing device is available.
