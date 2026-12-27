# Attribution

Symbol images are from **Mulberry Symbols** (https://mulberrysymbols.org),
© Steve Lee / Garry Paxton, licensed under CC-BY-SA 2.0 UK
(https://creativecommons.org/licenses/by-sa/2.0/uk/).
Symbols were renamed to app-internal ids but not otherwise modified.

Source repository: https://github.com/mulberrysymbols/mulberry-symbols
(symbols copied from the `EN/` directory of that repo).

Note: the project's `LICENSE.txt` and main license page currently point to
CC-BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/), while the
site's own "Recommended Attribution Text" (used above) cites "2.0 UK". Both
are CC-BY-SA with attribution + share-alike terms and both permit commercial
use, so this does not affect Bolo's ability to use the symbols commercially.

## Core-word board

The landscape core-word board adds 132 more Mulberry Symbols (plus 10 folder
pictures, reusing symbols from this set), under the same CC-BY-SA notice above
(Steve Lee / Garry Paxton, https://mulberrysymbols.org). They were renamed to
app-internal ids and not modified apart from inlining their CSS styles into
presentation attributes (tool/inline_svg_styles.py), which does not change how
they look.

## AI sentence model

AI sentences use **Qwen3 0.6B** by Alibaba Cloud, licensed under the Apache
License 2.0 (https://www.apache.org/licenses/LICENSE-2.0). The file is
`Qwen3-0.6B.litertlm`, used unmodified.

Source repository: https://huggingface.co/litert-community/Qwen3-0.6B
(commit `8d42ab5f1db14cad987fac57aeb17d070f9e180d`).

The file is not shipped inside the app. It is downloaded once from Hugging Face
when a parent turns on AI sentences.
