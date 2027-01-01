# frozen_string_literal: true

module SkillSupport
  module Testing
    # Words an ask and a stop as a skill's Reasons does, to give a module
    # that takes reasons:.
    module ExampleReasons
      module_function

      def stop(reason, **fields)
        Outcome.stop(reason, "#{reason}, in the skill's words", **fields)
      end

      def ask(reason, **details)
        { reason: reason, message: "#{reason}, in the skill's words", **details }
      end
    end
  end
end
