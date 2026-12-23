module Padrino
  module Contrib
    ##
    # This extension give to padrino the ability to change
    # their locale inspecting.
    #
    # ==== Usage
    #
    #   class MyApp < Padrino::Application
    #     register AutoLocale
    #     set :locales, [:en, :ru, :de] # First locale is the default locale
    #     set :locale_exclusive_paths, ['/js', '/css', '/img'] # asset uri paths which shouldn't be localized
    #   end
    #
    #   # view.haml
    #   =link_to "View this page in RU Version", switch_to_lang(:ru)
    #
    # So when we call an url like: /ru/blog/posts this extension set for you :ru as I18n.locale
    #
    # A String in locale_exclusive_paths excludes that path and everything below it
    # ('/js' excludes /js, /js.json and /js/app.js, not /jsfoo). With Warden, exclude
    # its failure path ('/unauthenticated') so failed logins reach the login page.
    #
    # Routes are localized when they're defined, so set locales and
    # locale_exclusive_paths before you define routes or register Padrino::Warden.
    #
    module AutoLocale
      module Helpers
        ##
        # This reload the page changing the I18n.locale
        #
        def switch_to_lang(lang)
          return unless settings.locales.include?(lang)
          return url("/#{lang}") if request.path_info == '/'
          url(request.path_info.sub(/\A\/#{I18n.locale}\b/, "/#{lang}"))
        end
      end # Helpers

      def self.registered(app)
        app.helpers Padrino::Contrib::AutoLocale::Helpers
        app.extend ClassMethods
        app.set :locales, [:en]
        app.set :locale_exclusive_paths, []
        app.before do
          # Gather excluded paths of this app, auto including sinatra-assetpack configuration
          exclusive_paths = settings.locale_exclusive_paths
          if settings.respond_to?(:assets) and
            settings.assets.respond_to?(:served) and
            settings.assets.served.is_a?(Hash)
            exclusive_paths += settings.assets.served.keys
          end

          # Default to the first locale
          I18n.locale = settings.locales.first

          # First check if the path starts with a known locale (the longest first: pt-BR before pt)
          if request.path_info =~ /\A\/(#{settings.locales.sort_by { |name| -name.length }.join('|')})\b/
            I18n.locale = $1.to_sym

          # Then check if the path is excluded
          elsif AutoLocale.excluded_path?(request.path_info, exclusive_paths)
            next

          # Root path "/" needs special treatment, as it doesn't contain any language parameter.
          elsif request.path_info =~ /^\/?$/
            # Try to guess the preferred language from the http header
            for browser_locale in (request.env['HTTP_ACCEPT_LANGUAGE'] || '').split(",")
              # A regional locale (:pt_br for pt-BR) wins over the language alone (:pt).
              tag = browser_locale.split(";").first.to_s.strip.downcase
              locale = [tag.sub('-', '_'), tag[/\A[^-]*/]].map(&:to_sym).find { |name| settings.locales.include?(name) }
              if locale
                I18n.locale = locale
                break
              end
            end
            # Then redirect from "/" to "/:lang" to match the new routing urls
            redirect url("/#{I18n.locale.to_s}/")

          # Return 404 not found for everything else
          else
            not_found
          end
        end

        def self.padrino_route_added(route, verb, path, args, options, block)
          # A Regexp can't be given a prefix safely: its pattern has to match the locale itself.
          return unless route.original_path.is_a?(String)
          app = block.binding.eval('settings')
          return if AutoLocale.excluded_path?(route.original_path, app.locale_exclusive_paths)
          route.path = "/:lang#{route.original_path}" unless route.original_path =~ /:lang(?!\w)/
          # :lang alone matches any word, so "/:lang/" or "(/:lang)?/" would also match an excluded path such as /admin.
          route.capture[:lang] ||= app.locales.map(&:to_s) if route.original_path =~ /\A[\/(?]*:lang(?!\w)/
        end

        ##
        # Takes a request's path or a route's, with its format (/admin.json) or without.
        #
        def self.excluded_path?(path, excluded_paths)
          paths = [path, path.sub(/(?:\(\.:format\)\?|\.[^.\/]+)\z/, '')].uniq
          excluded_paths.any? do |excluded_path|
            if excluded_path.is_a?(Regexp)
              paths.any? { |name| excluded_path.match?(name) }
            elsif excluded_path.is_a?(String)
              paths.include?(excluded_path) ||
                path.start_with?(excluded_path.end_with?("/") ? excluded_path : "#{excluded_path}/")
            end
          end
        end
      end

      module ClassMethods
        ##
        # We need to add always a lang to all our routes
        #
        def url(*args)
          params = args.last.is_a?(Hash) ? args.pop : {}
          params[:lang] ||= I18n.locale
          args << params
          super(*args)
        end
      end
    end # AutoLocale
  end # Contrib
end # Padrino
