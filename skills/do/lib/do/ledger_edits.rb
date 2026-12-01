# frozen_string_literal: true

module Do
  # The line changes record makes to the ledger's text, and to a pull
  # request's body, each leaving every other byte as it was.
  module LedgerEdits
    LINE_ENDING = /\r?\n\z/

    module_function

    # The line ending +body+ uses, "\r\n" once it has one.
    def newline(body)
      body.include?("\r\n") ? "\r\n" : "\n"
    end

    # +body+ with +line+ added at the end as a paragraph of its own: on
    # GitHub, a line straight after a list item would join that item.
    def append(body, line)
      ending = newline(body)
      text = body.empty? || body.end_with?("\n") ? body : "#{body}#{ending}"
      text = "#{text}#{ending}" unless text.empty? || text.lines.last.strip.empty?
      "#{text}#{line}#{ending}"
    end

    # +body+ with each line at +indices+ replaced by +line+, keeping its
    # line ending.
    def replace(body, indices, line)
      lines = body.lines
      indices.each { |index| lines[index] = "#{line}#{lines.fetch(index)[LINE_ENDING]}" }
      lines.join
    end
  end
end
