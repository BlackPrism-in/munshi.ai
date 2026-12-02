# Extractable components
## Sidebar
- Source: `public/index.html` nav.tabs + style.css @media (min-width:960px)
- Category: layout
- Description: desktop left nav with Munshi wordmark and 8 tab buttons
- Extractable props: activeItem (string, default: dashboard)
- Hardcoded: labels Dashboard, Ledger, Bills, Cashbook, Items, Reports, Test, More

## VoiceDock
- Source: `public/index.html` footer.dock
- Category: layout
- Description: photo button, large green mic, keyboard button, status line
- Extractable props: none
- Hardcoded: SVG icons, status text

## TopBar
- Source: `public/index.html` header.top
- Category: layout
- Description: shop icon + name + tagline, totals to get / to give
- Extractable props: shopName (string)
