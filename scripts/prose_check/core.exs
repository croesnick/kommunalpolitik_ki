# Pure checks behind scripts/prose_check.exs: extract prose from Markdown,
# Elixir and Lean files, measure it and report findings. No I/O here, so the
# rules are unit-tested (scripts/prose_check/test/core_test.exs).
#
# Findings come in two severities. An error breaks a written rule of the
# repo: a banned term from docs/sprachinventur.md, straight quotes in German
# prose, a table without a lead-in sentence, German prose in a code comment.
# A hint flags a stock phrase or a metric outside its corridor. Corridors are
# reference values measured on the repo's own documents
# (docs/research/2026-11-29-sprachqualitaet-labbook.md), not hard limits.

defmodule ProseCheck.Core do
  @moduledoc false

  @long_sentence 25

  # Reference corridors for German prose; see the labbook for how they were
  # measured.
  @corridors %{
    mean_words: {8.0, 16.0},
    long_share: {0.0, 0.10},
    nominal_share: {0.0, 0.05},
    passive_share: {0.0, 0.15},
    wstf: {0.0, 9.0}
  }

  # Stock phrases that add length without content. German entries follow the
  # usual style advice against Funktionsverbgefüge and filler; English
  # entries are common marketing words in generated text.
  @stock_phrases [
    {"es ist wichtig zu beachten", :de},
    {"spielt eine entscheidende rolle", :de},
    {"von zentraler bedeutung", :de},
    {"im rahmen von", :de},
    {"im wesentlichen", :de},
    {"in bezug auf", :de},
    {"hinsichtlich", :de},
    {"bezüglich", :de},
    {"seitens", :de},
    {"zur anwendung kommen", :de},
    {"eine vielzahl von", :de},
    {"nahtlos", :de},
    {"fundamental", :de},
    {"zusammenfassend lässt sich", :de},
    {"lässt sich festhalten", :de},
    {"erfolgt", :de},
    {"seamless", :en},
    {"leverage", :en},
    {"crucial", :en},
    {"delve", :en},
    {"it is important to note", :en},
    {"comprehensive", :en},
    {"obviously", :en}
  ]

  @de_words ~w(der die das und nicht ist ein eine einen mit für auf den dem des sich auch wird werden oder wie bei nur noch im zum zur aus wenn dann)
  @en_words ~w(the and is of to in a an for with not that this it are be on by or as from when then its only)

  @abbreviations [
    "z. B.",
    "d. h.",
    "u. a.",
    "bzw.",
    "ggf.",
    "vgl.",
    "usw.",
    "etc.",
    "Nr.",
    "Abb.",
    "e.g.",
    "i.e.",
    "vs."
  ]

  ## Extraction

  @doc "Prose segments of a file: maps with kind, text, first, last, lang."
  def segments(path, content) do
    lines = String.split(content, "\n")

    case Path.extname(path) do
      ".md" -> markdown(lines, 1)
      ".mdx" -> lines |> mdx_prose() |> markdown(1)
      ext when ext in [".ex", ".exs"] -> code_docs(lines, :elixir)
      ".lean" -> code_docs(lines, :lean)
      _ -> []
    end
  end

  @doc "Splits Markdown lines into blocks, skipping fenced code."
  def markdown(lines, offset) do
    lines
    |> Enum.with_index(offset)
    |> drop_fences()
    |> Enum.chunk_while(nil, &chunk_block/2, &flush_block/1)
    |> Enum.reject(&is_nil/1)
    |> mark_lead_ins()
    |> Enum.map(&Map.put(&1, :lang, language(&1.text)))
  end

  # MDX is Markdown plus frontmatter, imports and JSX. Frontmatter, imports
  # and tags that span lines become blank lines; a tag inside a line becomes
  # a space, so its prose stays. Line numbers do not move.
  defp mdx_prose(lines) do
    {kept, _} =
      Enum.map_reduce(lines, :start, fn line, state ->
        cond do
          state in [:start, :front] and String.trim(line) == "---" ->
            {"", if(state == :start, do: :front, else: nil)}

          state == :front ->
            {"", :front}

          state == :tag ->
            {"", if(String.contains?(line, ">"), do: nil, else: :tag)}

          Regex.match?(~r/^\s*(import|export)\s/, line) ->
            {"", nil}

          Regex.match?(~r/^\s*<[A-Za-z][^>]*$/, line) ->
            {"", :tag}

          true ->
            {String.replace(line, ~r/<[^>]*>/, " "), nil}
        end
      end)

    kept
  end

  defp drop_fences(numbered) do
    {kept, _} =
      Enum.map_reduce(numbered, false, fn {line, n}, in_fence ->
        fence? = Regex.match?(~r/^\s*(```|~~~)/, line)

        cond do
          fence? -> {{"", n}, not in_fence}
          in_fence -> {{"", n}, true}
          true -> {{line, n}, false}
        end
      end)

    kept
  end

  defp block_kind(line) do
    cond do
      String.trim(line) == "" -> :blank
      Regex.match?(~r/^\s*#+\s/, line) -> :heading
      Regex.match?(~r/^\s*\|/, line) -> :table
      Regex.match?(~r/^\s*([-*+]|\d+\.)\s/, line) -> :list_item
      true -> :paragraph
    end
  end

  defp chunk_block({line, n}, acc) do
    kind = block_kind(line)
    text = String.trim(line)

    case {kind, acc} do
      {:blank, nil} ->
        {:cont, nil}

      {:blank, block} ->
        {:cont, block, nil}

      {:heading, nil} ->
        {:cont, new_block(:heading, text, n), nil}

      {:heading, block} ->
        {:cont, block, new_block(:heading, text, n)}

      {k, nil} ->
        {:cont, new_block(k, text, n)}

      {:table, %{kind: :table} = b} ->
        {:cont, extend(b, text, n)}

      {:paragraph, %{kind: k} = b} when k in [:paragraph, :list_item] ->
        {:cont, extend(b, text, n)}

      {k, block} ->
        {:cont, block, new_block(k, text, n)}
    end
  end

  defp flush_block(nil), do: {:cont, nil}
  defp flush_block(block), do: {:cont, block, nil}

  defp new_block(kind, text, n), do: %{kind: kind, text: text, first: n, last: n}
  defp extend(block, text, n), do: %{block | text: block.text <> "\n" <> text, last: n}

  defp mark_lead_ins(blocks) do
    {marked, _} =
      Enum.map_reduce(blocks, nil, fn block, previous ->
        {Map.put(block, :lead_in, previous && previous.kind), block}
      end)

    marked
  end

  # Doc comments and line comments of Elixir and Lean code, each parsed as
  # Markdown so that code samples inside docs are skipped.
  defp code_docs(lines, flavour) do
    {docs, comments} = lines |> Enum.with_index(1) |> split_heredocs(flavour)

    (doc_blocks(docs, flavour) ++ line_comments(comments, flavour))
    |> Enum.map(&Map.put(&1, :code, true))
  end

  defp doc_blocks(numbered, :elixir) do
    numbered
    |> Enum.chunk_while(nil, &elixir_doc/2, fn acc -> {:cont, acc && finish_doc(acc), nil} end)
    |> Enum.reject(&is_nil/1)
    |> Enum.flat_map(fn {first, body} -> markdown(body, first) end)
  end

  defp doc_blocks(numbered, :lean) do
    numbered
    |> Enum.chunk_while(nil, &lean_doc/2, fn acc -> {:cont, acc && finish_doc(acc), nil} end)
    |> Enum.reject(&is_nil/1)
    |> Enum.flat_map(fn {first, body} -> markdown(body, first) end)
  end

  defp elixir_doc({line, n}, nil) do
    if Regex.match?(~r/^\s*@(moduledoc|doc|typedoc)\s+~?[sS]?"""\s*$/, line),
      do: {:cont, {n + 1, []}},
      else: {:cont, nil}
  end

  defp elixir_doc({line, _n}, {first, body}) do
    if Regex.match?(~r/^\s*"""\s*$/, line),
      do: {:cont, finish_doc({first, body}), nil},
      else: {:cont, {first, [line | body]}}
  end

  defp lean_doc({line, n}, nil) do
    case Regex.run(~r{^\s*/-[-!]\s?(.*)$}, line) do
      [_, rest] ->
        if String.contains?(rest, "-/"),
          do: {:cont, {n, [String.replace(rest, "-/", "")]} |> finish_doc(), nil},
          else: {:cont, {n, [rest]}}

      nil ->
        {:cont, nil}
    end
  end

  defp lean_doc({line, _n}, {first, body}) do
    if String.contains?(line, "-/"),
      do: {:cont, finish_doc({first, [String.replace(line, "-/", "") | body]}), nil},
      else: {:cont, {first, [line | body]}}
  end

  defp finish_doc({first, body}), do: {first, Enum.reverse(body)}

  defp line_comments(numbered, flavour) do
    marker = if flavour == :elixir, do: ~r/^\s*#(?![!{])\s?(.*)$/, else: ~r/^\s*--\s?(.*)$/

    numbered
    |> Enum.map(fn {line, n} -> {Regex.run(marker, line), n} end)
    |> Enum.chunk_by(fn {match, _} -> is_nil(match) end)
    |> Enum.reject(fn [{match, _} | _] -> is_nil(match) end)
    |> Enum.map(fn group ->
      text = Enum.map_join(group, "\n", fn {[_, rest], _} -> String.trim(rest) end)
      {_, first} = hd(group)
      {_, last} = List.last(group)
      %{kind: :comment, text: text, first: first, last: last, lead_in: nil, lang: language(text)}
    end)
  end

  # Blanks the lines inside Elixir heredocs and sigils with triple quotes, so
  # that a `#` in a test fixture does not count as a comment.
  # Lines for doc blocks (everything but string heredocs, such as test
  # fixtures) and lines for line comments (code outside any heredoc).
  defp split_heredocs(numbered, :lean), do: {numbered, numbered}

  defp split_heredocs(numbered, :elixir) do
    marked = heredoc_marks(numbered)

    {for({line, n, mark} <- marked, do: {if(mark == :string, do: "", else: line), n}),
     for({line, n, mark} <- marked, do: {if(mark == :code, do: line, else: ""), n})}
  end

  # Marks each line as :code, :doc (inside a @doc heredoc) or :string (any
  # other heredoc). A heredoc ends only at its own delimiter, so a """
  # inside a ''' fixture is content.
  defp heredoc_marks(numbered) do
    {marked, _} =
      Enum.map_reduce(numbered, nil, fn {line, n}, open ->
        delim = Enum.find([~s("""), "'''"], &odd_count?(line, &1))

        cond do
          open != nil ->
            {kind, d} = open
            {{line, n, kind}, if(odd_count?(line, d), do: nil, else: open)}

          Regex.match?(~r/^\s*@(moduledoc|doc|typedoc)\s+~?[sS]?"""\s*$/, line) ->
            {{line, n, :code}, {:doc, ~s(""")}}

          delim ->
            {{line, n, :string}, {:string, delim}}

          true ->
            {{line, n, :code}, nil}
        end
      end)

    marked
  end

  defp odd_count?(line, delim), do: rem(length(:binary.matches(line, delim)), 2) == 1

  @doc "Guesses the language of a text from function words: :de, :en or :unknown."
  def language(text) do
    words = text |> plain() |> words() |> Enum.map(&String.downcase/1)
    de = Enum.count(words, &(&1 in @de_words))
    en = Enum.count(words, &(&1 in @en_words))

    cond do
      de >= 2 and de > en -> :de
      en >= 2 and en > de -> :en
      true -> :unknown
    end
  end

  ## Text helpers

  @doc "Removes Markdown markup; inline code becomes one placeholder word."
  def plain(text) do
    text
    |> String.replace(~r/`[^`]*`/u, "Code")
    |> String.replace(~r/!?\[([^\]]*)\]\([^)]*\)/u, "\\1")
    |> String.replace(~r/<[^>]+>/u, " ")
    |> String.replace(~r/[*_]{1,3}/u, "")
    |> String.replace(~r/^\s*([-*+]|\d+\.|#+)\s+/mu, "")
  end

  @doc "Words of a text: letter runs, hyphenated compounds count once."
  def words(text), do: Regex.scan(~r/\p{L}[\p{L}\p{N}-]*/u, text) |> List.flatten()

  @doc "Sentences of a prose block."
  def sentences(text) do
    protected =
      Enum.reduce(@abbreviations, text |> plain() |> String.replace("\n", " "), fn abbr, acc ->
        String.replace(acc, abbr, String.replace(abbr, ".", "․"))
      end)

    protected
    |> String.split(~r/(?<=[.!?:])\s+(?=[„"(\p{Lu}0-9])/u, trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(words(&1) == []))
  end

  # Text outside inline code and outside quotations, where a term is used
  # rather than mentioned. Removed spans keep their line breaks, so an
  # offset in the result still maps to the right line.
  defp used_text(text) do
    text
    |> String.replace(~r/`[^`]*`/u, &blank/1)
    |> String.replace(~r/„[^“]*“|“[^”]*”|"[^"]*"|»[^«]*«/u, &blank/1)
  end

  defp blank(span), do: String.replace(span, ~r/[^\n]/u, "") <> " "

  ## Banned terms

  @doc """
  Banned terms from docs/sprachinventur.md: the first column of the table
  headed "Alt (verboten)", every term a table row marks as FEHLFORM, and
  every row whose decision column starts with "ersetzen" or "nie verwenden".
  """
  def banned_terms(inventory) do
    rows = Regex.scan(~r/^\|(.+)\|\s*$/m, inventory) |> Enum.map(fn [_, row] -> row end)

    forbidden =
      inventory
      |> String.split(~r/^\|\s*Alt \(verboten\).*$/m, parts: 2)
      |> case do
        [_, rest] -> rest |> String.split(~r/\n\s*\n/, parts: 2) |> hd()
        _ -> ""
      end
      |> then(&Regex.scan(~r/^\|([^|]+)\|/m, &1))
      |> Enum.map(fn [_, cell] -> cell end)
      |> Enum.reject(&String.starts_with?(String.trim(&1), "---"))

    fehlformen =
      rows
      |> Enum.filter(&String.contains?(&1, "FEHLFORM"))
      |> Enum.map(fn row ->
        case Regex.run(~r/„([^“]+)“\s*FEHLFORM/u, row) do
          [_, term] -> term
          nil -> row |> String.split("|") |> hd() |> String.split("→") |> hd()
        end
      end)

    replaced =
      rows
      |> Enum.map(&String.split(&1, "|"))
      |> Enum.filter(fn cells ->
        length(cells) >= 3 and
          String.match?(String.trim(Enum.at(cells, 2)), ~r/^(ersetzen|nie verwenden)/u)
      end)
      |> Enum.map(&(&1 |> hd() |> String.split("→") |> hd()))

    # A term with a parenthetical qualifier is banned only in that sense
    # ("Kanal (pi → Vermittler)"), which needs judgement, not a regex.
    (forbidden ++ fehlformen ++ replaced)
    |> Enum.flat_map(&String.split(&1, ";"))
    |> Enum.reject(&String.contains?(&1, "("))
    |> Enum.map(&clean_term/1)
    |> Enum.reject(&(&1 == "" or length(String.split(&1)) > 3))
    |> Enum.uniq()
  end

  defp clean_term(cell) do
    cell
    |> String.replace(~r/\([^)]*\)/u, "")
    |> String.replace(~r/[„“"*]/u, "")
    |> String.trim()
  end

  ## Findings

  @doc "Errors and hints for the segments of one file."
  def findings(segments, banned) do
    Enum.flat_map(segments, &segment_findings(&1, banned))
  end

  defp segment_findings(segment, banned) do
    (term_errors(segment, banned) ++
       quote_errors(segment) ++
       table_errors(segment) ++ comment_errors(segment) ++ phrase_hints(segment))
    |> Enum.filter(&(not Map.has_key?(segment, :only) or MapSet.member?(segment.only, &1.line)))
  end

  # Tables carry prose too, so banned terms count there as well. Each line
  # with a hit is reported on its own, not once at the start of the block.
  defp term_errors(s, banned) do
    used = used_text(s.text)

    for term <- banned,
        line <- hit_lines(~r/(?<!\p{L})#{Regex.escape(term)}/iu, used, s.first),
        do:
          finding(
            :error,
            %{s | first: line},
            "Fehlform „#{term}“ laut docs/sprachinventur.md ersetzen"
          )
  end

  defp hit_lines(regex, text, first) do
    regex
    |> Regex.scan(text, return: :index)
    |> Enum.map(fn [{offset, _} | _] -> first + count_breaks(binary_part(text, 0, offset)) end)
    |> Enum.uniq()
  end

  defp count_breaks(text), do: text |> :binary.matches("\n") |> length()

  # The line a whole-segment finding points to: the first changed line, or
  # the first line of an unchanged check.
  defp anchor(%{only: only} = s), do: Enum.find(s.first..s.last, &MapSet.member?(only, &1))
  defp anchor(s), do: s.first

  defp quote_errors(%{lang: :de, kind: kind} = s)
       when kind in [:paragraph, :list_item, :heading, :table] do
    text =
      s.text |> String.replace(~r/`[^`]*`/u, &blank/1) |> String.replace(~r/<[^>]+>/u, &blank/1)

    for line <- hit_lines(~r/"/, text, s.first),
        do:
          finding(
            :error,
            %{s | first: line},
            "gerade Anführungszeichen in deutscher Prosa, „…“ verwenden"
          )
  end

  defp quote_errors(_segment), do: []

  defp table_errors(%{kind: :table, lead_in: lead}) when lead in [:paragraph, :list_item], do: []

  defp table_errors(%{kind: :table} = s),
    do: [finding(:error, s, "Tabelle ohne einleitenden Satz: sagen, was die Tabelle zeigt")]

  defp table_errors(_segment), do: []

  defp comment_errors(%{lang: :de} = s) do
    if Map.get(s, :code, false),
      do: [
        finding(
          :error,
          %{s | first: anchor(s)},
          "deutscher Kommentar in englischem Code (Sprachregelung, AGENTS.md)"
        )
      ],
      else: []
  end

  defp comment_errors(_segment), do: []

  defp phrase_hints(%{kind: kind, lang: lang} = s) when kind != :table do
    used = used_text(s.text) |> String.downcase()

    for {phrase, phrase_lang} <- @stock_phrases,
        phrase_lang == lang,
        line <- hit_lines(~r/(?<!\p{L})#{Regex.escape(phrase)}(?!\p{L})/u, used, s.first),
        do:
          finding(:hint, %{s | first: line}, "Floskel „#{phrase}“: streichen oder konkret sagen")
  end

  defp phrase_hints(_segment), do: []

  defp finding(severity, segment, message),
    do: %{severity: severity, line: segment.first, message: message}

  ## Profile

  @doc "Metrics of the German prose segments, each with its corridor verdict."
  def profile(segments) do
    prose =
      segments
      |> Enum.filter(&(&1.lang == :de and &1.kind in [:paragraph, :list_item]))
      |> Enum.map(&%{&1 | text: measured_text(&1)})

    sentences = Enum.flat_map(prose, &sentences(&1.text))
    lengths = Enum.map(sentences, &length(words(&1)))
    all_words = Enum.flat_map(sentences, &words/1)
    n = max(length(sentences), 1)
    w = max(length(all_words), 1)
    bold = Enum.sum(Enum.map(prose, &length(Regex.scan(~r/\*\*[^*]+\*\*/u, &1.text))))

    metrics = %{
      sentences: length(sentences),
      words: length(all_words),
      mean_words: Enum.sum(lengths) / n,
      max_words: Enum.max(lengths, fn -> 0 end),
      long_share: Enum.count(lengths, &(&1 > @long_sentence)) / n,
      nominal_share: Enum.count(all_words, &nominal?/1) / w,
      passive_share: Enum.count(sentences, &passive?/1) / n,
      bold_per_1000: bold * 1000 / w,
      wstf: wstf(sentences, all_words)
    }

    verdicts =
      for {key, {low, high}} <- @corridors, into: %{} do
        {key, metrics[key] >= low and metrics[key] <= high}
      end

    %{metrics: metrics, corridors: @corridors, in_corridor: verdicts}
  end

  defp nominal?(word),
    do: Regex.match?(~r/^\p{Lu}\p{L}*(ung|heit|keit|ität|tion|ismus)(en|s)?$/u, word)

  defp passive?(sentence) do
    Regex.match?(~r/\b(wird|werden|wurde|wurden)\b/u, sentence) and
      Regex.match?(~r/(?<!\p{L})ge\p{Ll}{2,}(t|en)(?!\p{L})|\p{Ll}iert(?!\p{L})/u, sentence)
  end

  # Wiener Sachtextformel 1 (Bamberger/Vanecek 1984) with percentages and a
  # vowel-group syllable count. Experimental: identifiers and formulas in
  # technical text distort it.
  defp wstf([], _words), do: 0.0

  defp wstf(sentences, words) do
    w = max(length(words), 1)
    syllables = Enum.map(words, &syllables/1)
    ms = Enum.count(syllables, &(&1 >= 3)) * 100 / w
    iw = Enum.count(words, &(String.length(&1) > 6)) * 100 / w
    es = Enum.count(syllables, &(&1 == 1)) * 100 / w
    sl = length(words) / length(sentences)
    0.1935 * ms + 0.1672 * sl + 0.1297 * iw - 0.0327 * es - 0.875
  end

  defp syllables(word) do
    word
    |> String.downcase()
    |> then(&Regex.scan(~r/[aeiouäöüy]+/u, &1))
    |> length()
    |> max(1)
  end

  ## Diff filter

  @doc "Changed line numbers of the new side from `git diff -U0` output."
  def changed_lines(diff) do
    ~r/^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@/m
    |> Regex.scan(diff)
    |> Enum.flat_map(fn
      [_, start] ->
        [String.to_integer(start)]

      [_, _start, "0"] ->
        []

      [_, start, count] ->
        Enum.to_list(
          String.to_integer(start)..(String.to_integer(start) + String.to_integer(count) - 1)
        )
    end)
    |> MapSet.new()
  end

  @doc """
  The segments that overlap the changed lines. Each keeps its whole text, so
  a quotation that starts on an unchanged line still counts as mention, and
  carries the changed lines in `:only`: findings/2 keeps only findings on
  those lines. The language of a code comment is judged from its changed
  lines, so a new English line in an old German block is no error.
  """
  def touched(segments, changed) do
    for s <- segments, Enum.any?(s.first..s.last, &MapSet.member?(changed, &1)) do
      only = MapSet.filter(changed, &(&1 in s.first..s.last))
      s = Map.put(s, :only, only)

      if Map.get(s, :code, false),
        do: %{s | lang: language(changed_text(s))},
        else: s
    end
  end

  # The profile of a touched segment measures its changed lines only.
  defp measured_text(%{only: _} = s), do: changed_text(s)
  defp measured_text(s), do: s.text

  defp changed_text(s) do
    s.text
    |> String.split("\n")
    |> Enum.with_index(s.first)
    |> Enum.filter(fn {_, n} -> MapSet.member?(s.only, n) end)
    |> Enum.map_join("\n", &elem(&1, 0))
  end
end
