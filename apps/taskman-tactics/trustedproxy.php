<?php

// Render ends HTTPS in front of this container, so trust its forwarded headers.
return ['proxies' => '*'];
