// AppUtilities.mm

#import <Foundation/Foundation.h>
#include <JuceHeader.h>
#include "AppUtilities.h"

#import <UIKit/UIKit.h>
@class UIInteraction;

// Define the global (declared as extern in AppUtilities.h)
bool selectDirectoryToggleState = false;

//==============================================================================
// Standalone alert persistence helper (iOS-safe, sandboxed)

juce::PropertiesFile& getStandaloneProperties()
{
    static std::unique_ptr<juce::PropertiesFile> props;

    if (props == nullptr)
    {
        juce::PropertiesFile::Options options;
        options.applicationName   = "URL Beamer";     // base name of the file
        options.folderName        = "URL Beamer";     // subfolder inside the app data location
        options.filenameSuffix    = "properties";     // -> "URL Beamer.properties"
        options.storageFormat     = juce::PropertiesFile::storeAsXML;
        options.commonToAllUsers  = false;
        options.osxLibrarySubFolder  = "Application Support"; // important also in iOS !

        props = std::make_unique<juce::PropertiesFile> (options);
//      juce::Logger::writeToLog ("Properties file: " + props->getFile().getFullPathName());
    }
    return *props;
}
// ---- Alert flag -------------------------------------------------------------
bool shouldSuppressStandaloneAlert()
{
    return getStandaloneProperties().getBoolValue ("suppressStandaloneAlert", false);
}
void setSuppressStandaloneAlert (bool shouldSuppress)
{
    auto& pf = getStandaloneProperties();
    pf.setValue ("suppressStandaloneAlert", shouldSuppress);
    pf.saveIfNeeded();
}
// ---- selectDirectoryToggleState --------------------------------------------
bool getStandaloneSelectDirectoryToggleState()
{
    return getStandaloneProperties().getBoolValue ("selectDirectoryToggleState", false);
}
void setStandaloneSelectDirectoryToggleState (bool state)
{
    auto& pf = getStandaloneProperties();
    pf.setValue ("selectDirectoryToggleState", state);
    pf.saveIfNeeded();
}
// ---- lastUsedFile -----------------------------------------------------------
juce::String getStandaloneLastUsedFilePath()
{
    return getStandaloneProperties().getValue ("lastUsedFile", "");
}
void setStandaloneLastUsedFilePath (const juce::String& path)
{
    auto& pf = getStandaloneProperties();
    pf.setValue ("lastUsedFile", path);
    pf.saveIfNeeded();
}
// ---- open last file on startup ---------------------------------------------
bool getStandaloneOpenLastUsedFileOnStartup()
{
    return getStandaloneProperties().getBoolValue ("openLastUsedFileOnStartup", true);
}
void setStandaloneOpenLastUsedFileOnStartup (bool shouldOpen)
{
    auto& pf = getStandaloneProperties();
    pf.setValue ("openLastUsedFileOnStartup", shouldOpen);
    pf.saveIfNeeded();
}
// ---- Safe Mode Check on startup ---------------------------------------------
bool getStandaloneAutoloadInProgress()
{
    return getStandaloneProperties().getBoolValue ("autoloadInProgress", false);
}
void setStandaloneAutoloadInProgress (bool inProgress)
{
    auto& pf = getStandaloneProperties();
    pf.setValue ("autoloadInProgress", inProgress);
    pf.saveIfNeeded();
}

//==============================================================================
// File / app-group utilities

juce::File getAppGroupDirectory()
{
	if (selectDirectoryToggleState)
	{   // "Documents" Directory (Button On-state)
		return juce::File::getSpecialLocation (juce::File::userDocumentsDirectory);
	}
	else
	{
		// Default: AppGroup Directory (Off-state)
		NSFileManager* fileManager = [NSFileManager defaultManager];
		NSURL* groupURL = [fileManager containerURLForSecurityApplicationGroupIdentifier:@"group.com.JosefNovotny.URLBeamer"];
		if (groupURL == nil)
		{
			juce::Logger::writeToLog ("Failed to locate App Group directory.");
			return juce::File();
		}
		return juce::File ([groupURL.path UTF8String]);
	}
}

//==============================================================================
//==============================================================================
// Local view geometry, independent of the device's full display.
IOSLayoutContext getIOSLayoutContext (juce::Component& component)
{
    IOSLayoutContext result;
    auto* peer = component.getPeer();
    if (peer == nullptr) return result;
    auto* view = (UIView*) peer->getNativeHandle();
    if (view == nil) return result;
    result.isIPad = view.traitCollection.userInterfaceIdiom == UIUserInterfaceIdiomPad;
    const auto area = peer->getAreaCoveredBy (component);
    if (view.window == nil || area.isEmpty() || ! component.isShowing()) return result;

    // getAreaCoveredBy is in native peer units, including JUCE's scale factor.
    const auto safe = view.safeAreaLayoutGuide.layoutFrame;
    const auto scaleX = (double) component.getWidth() / area.getWidth();
    const auto scaleY = (double) component.getHeight() / area.getHeight();
    const auto inset = [] (double distance, double scale, int extent)
    {
        return juce::jlimit (0, extent, (int) std::ceil (juce::jmax (0.0, distance) * scale));
    };
    result.safeInsets = juce::BorderSize<int> (
        inset (CGRectGetMinY (safe) - area.getY(), scaleY, component.getHeight()),
        inset (CGRectGetMinX (safe) - area.getX(), scaleX, component.getWidth()),
        inset (area.getBottom() - CGRectGetMaxY (safe), scaleY, component.getHeight()),
        inset (area.getRight() - CGRectGetMaxX (safe), scaleX, component.getWidth()));
    
    result.available = true;
    return result;
}

ContentLayoutMetrics getContentLayoutMetrics (juce::Component& component)
{
    const auto context = getIOSLayoutContext (component);
    const auto safe = context.safeInsets;
    const bool standalone = juce::JUCEApplicationBase::isStandaloneApp();
    const bool portrait = component.getHeight() > component.getWidth();
    ContentLayoutMetrics result;
    result.topInset = safe.getTop();
    result.bottomInset = safe.getBottom();
	// Plugin: use width-based margins with safe area protection (for wide layouts only).
    if (! standalone)
    {
        if (component.getWidth() > 560)
        {
            result.leftMargin  = juce::jmax (64, safe.getLeft());
            result.rightMargin = juce::jmax (64, safe.getRight());
        }
        else
        {
            result.leftMargin  = 8;
            result.rightMargin = 8;
        }
        return result;
    }
    // Standalone
    // The closed Duo's portrait-sized window is wider than a conventional iPhone.
    // Use window geometry rather than identifying a particular device model.
    result.compactWidePhonePortrait = standalone && ! context.isIPad && portrait
                                   && component.getWidth() >= 450
                                   && component.getWidth() < 560;
    int designMargin = 8;
    if (context.isIPad)   // iPad
    {
        result.topInset = juce::jmax (76, result.topInset);
        result.topPadding = 6;
        designMargin = portrait ? 8 : 64;
    }
    else                  // iPhone
    {
        result.topPadding = portrait && ! result.compactWidePhonePortrait ? 8 : 30;
    }
    result.leftMargin = safe.getLeft() + designMargin;
    result.rightMargin = safe.getRight() + designMargin;
    if (! context.isIPad && ! portrait)
    {
        // Intentional visual centring, separate from each edge's required protection.
        const int balanceLeft = juce::jmax (0, safe.getRight() - safe.getLeft());
        const int balanceRight = juce::jmax (0, safe.getLeft() - safe.getRight());
        result.leftMargin += balanceLeft;
        result.rightMargin += balanceRight;
    }
    return result;
}

@interface URLBeamerLayoutProbe : UIView
{
@public
    std::function<void()> layoutChanged;
}
@end

@implementation URLBeamerLayoutProbe
- (void)safeAreaInsetsDidChange
{
    [super safeAreaInsetsDidChange];
    if (layoutChanged) layoutChanged();
}
- (void)layoutSubviews
{
    [super layoutSubviews];
    if (layoutChanged) layoutChanged();
}
- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (layoutChanged) layoutChanged();
}
@end

struct IOSLayoutObserver::Impl : private juce::ComponentListener, private juce::AsyncUpdater
{
    Impl (juce::Component& owner, std::function<void()> callback)
        : component (owner), onChange (std::move (callback))
    {
        probe = [[URLBeamerLayoutProbe alloc] initWithFrame:CGRectZero];
        probe.userInteractionEnabled = NO;
        probe.isAccessibilityElement = NO;
        probe.accessibilityElementsHidden = YES;
        probe.backgroundColor = UIColor.clearColor;
        probe.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        probe->layoutChanged = [this] { triggerAsyncUpdate(); };
        component.addComponentListener (this);
        attach();
    }

    ~Impl() override
    {
        component.removeComponentListener (this);
        probe->layoutChanged = {};
        [probe removeFromSuperview];
        [probe release];
        cancelPendingUpdate();
    }

    void attach()
    {
        auto* peer = component.getPeer();
        auto* view = peer != nullptr ? (UIView*) peer->getNativeHandle() : nil;
        if (probe.superview != view)
        {
            [probe removeFromSuperview];
            if (view != nil)
            {
                probe.frame = view.bounds;
                [view addSubview:probe];
            }
        }
        triggerAsyncUpdate();
    }

    void componentParentHierarchyChanged (juce::Component&) override { attach(); }
    void componentVisibilityChanged (juce::Component&) override { attach(); }
    void componentMovedOrResized (juce::Component&, bool, bool) override { attach(); }
    void handleAsyncUpdate() override { if (onChange) onChange(); }

    juce::Component& component;
    std::function<void()> onChange;
    URLBeamerLayoutProbe* probe = nil;
};

IOSLayoutObserver::IOSLayoutObserver (juce::Component& component, std::function<void()> callback)
    : impl (std::make_unique<Impl> (component, std::move (callback))) {}

IOSLayoutObserver::~IOSLayoutObserver() = default;
//==============================================================================
// Track the editor that had focus when iOS dismissed the keyboard. This avoids
// restarting input on ordinary taps, including when a hardware keyboard is used.
static juce::Component::SafePointer<juce::TextEditor> dismissedKeyboardEditor;

void observeIOSKeyboardDismissal()
{
    static const bool observing = [] {
        auto* center = [NSNotificationCenter defaultCenter];
        [center addObserverForName: UIKeyboardWillHideNotification object: nil
                             queue: [NSOperationQueue mainQueue]
                        usingBlock: ^(NSNotification*) {
            dismissedKeyboardEditor = dynamic_cast<juce::TextEditor*> (juce::Component::getCurrentlyFocusedComponent());
            if (dismissedKeyboardEditor != nullptr)
                hideIOSMenuNative();
        }];
        [center addObserverForName: UIKeyboardWillShowNotification object: nil
                             queue: [NSOperationQueue mainQueue]
                        usingBlock: ^(NSNotification*) {
            dismissedKeyboardEditor = nullptr;
        }];
        return true;
    }();
    juce::ignoreUnused (observing);
}

bool reopenIOSKeyboardIfDismissed (juce::TextEditor& editor)
{
    if (dismissedKeyboardEditor.getComponent() != &editor
        || ! editor.hasKeyboardFocus (false) || ! editor.isTextInputActive())
        return false;

    auto* peer = editor.getPeer();
    auto* view = peer != nullptr ? (UIView*) peer->getNativeHandle() : nil;
    if (view == nil || view.window == nil)
        return false;

    // JUCE installs its UITextInput as a direct subview of the peer's UIView.
    Class inputClass = NSClassFromString (@"JuceTextView");
    if (inputClass == Nil)
        return false;

    for (UIView* input in view.subviews)
    {
        if ([input isKindOfClass: inputClass])
        {
            dismissedKeyboardEditor = nullptr;
            if ([input isFirstResponder])
                [input resignFirstResponder];
            return [input becomeFirstResponder];
        }
    }
    return false;
}

//==============================================================================
// Auto scroll
int getIOSKeyboardOverlap (juce::Component& component, int clearance)
{
    if (auto* peer = component.getPeer())
    {
        if (auto* view = (UIView*) peer->getNativeHandle())
        {
            [view layoutIfNeeded];
            const auto keyboardFrame = view.keyboardLayoutGuide.layoutFrame;
            const auto keyboardHeight = CGRectGetHeight (keyboardFrame);
            // When the keyboard is hidden, the keyboard layout guide
            // only represents the bottom safe-area region.
            if (keyboardHeight <= view.safeAreaInsets.bottom + 1.0)
                return 0;
            const auto componentBounds = peer->getAreaCoveredBy (component);
            if (componentBounds.isEmpty() || view.window == nil) return 0;
            const auto componentBottom = static_cast<float> (componentBounds.getBottom());
            auto keyboardTop = static_cast<float> (CGRectGetMinY (keyboardFrame));

            const auto scaleY = (float) component.getHeight() / componentBounds.getHeight();
            const auto overlap = (componentBottom - keyboardTop) * scaleY + static_cast<float> (clearance);
            return overlap > 0.0f ? (int) std::ceil (overlap) : 0;
        }
    }
    return 0;
}

//==============================================================================
// iOS 16+ Edit Menu delegate (Cut/Copy/Paste)
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 160000

static juce::Component::SafePointer<juce::TextEditor> gCurrentMenuEditor;
API_AVAILABLE(ios(16.0))
static UIEditMenuInteraction* gCurrentEditMenuInteraction = nil;

@interface JuceEditMenuDelegate : NSObject <UIEditMenuInteractionDelegate>
@end

@implementation JuceEditMenuDelegate

- (UIMenu*)editMenuInteraction:(UIEditMenuInteraction*)interaction
          menuForConfiguration:(UIEditMenuConfiguration*)configuration
              suggestedActions:(NSArray<UIMenuElement*>*)suggestedActions API_AVAILABLE(ios(16.0))
{
    (void) interaction;
    (void) configuration;

    auto editor = gCurrentMenuEditor;

    const bool hasSelection = (editor != nullptr)
                           && (editor->getHighlightedRegion().getLength() > 0);
    
    const bool hasText = (editor != nullptr)
                      && editor->getTotalNumChars() > 0;

    const bool allTextSelected = hasText
                              && editor->getHighlightedRegion().getStart() == 0
                              && editor->getHighlightedRegion().getEnd()
                                     == editor->getTotalNumChars();

    const bool canPaste = [[UIPasteboard generalPasteboard] hasStrings]
                       || [[UIPasteboard generalPasteboard] hasURLs];

    UIAction* cutAction =
        [UIAction actionWithTitle:@"Cut"
                            image:nil
                       identifier:nil
                          handler:^(__kindof UIAction* action)
        {
            (void) action;
            if (editor != nullptr) editor->cutToClipboard();
        }];

    UIAction* copyAction =
        [UIAction actionWithTitle:@"Copy"
                            image:nil
                       identifier:nil
                          handler:^(__kindof UIAction* action)
        {
            (void) action;
            if (editor != nullptr) editor->copyToClipboard();
        }];

    UIAction* pasteAction =
        [UIAction actionWithTitle:@"Paste"
                            image:nil
                       identifier:nil
                          handler:^(__kindof UIAction* action)
        {
            (void) action;
            if (editor != nullptr) editor->pasteFromClipboard();
        }];
        
    UIAction* selectAllAction =
		[UIAction actionWithTitle:@"Select All"
							image:nil
					   identifier:nil
						  handler:^(__kindof UIAction* action)
		{
			(void) action;
			if (editor == nullptr) return;
			editor->selectAll();
	
			auto safeEditor = editor;
			// Reopen the menu after UIKit has finished dismissing the current one.
			juce::Timer::callAfterDelay (100, [safeEditor] {
				if (safeEditor == nullptr) return;
				if (safeEditor->getHighlightedRegion().getLength() > 0)
					showIOSMenuNative (*safeEditor);
			});
		}];
        
    // Disable items when they don't apply
    if (!hasSelection) {
        cutAction.attributes  = UIMenuElementAttributesDisabled;
        copyAction.attributes = UIMenuElementAttributesDisabled;
    }
    if (!canPaste)
        pasteAction.attributes = UIMenuElementAttributesDisabled;
        
    if (!hasText || allTextSelected)
        selectAllAction.attributes = UIMenuElementAttributesDisabled;

    NSMutableArray<UIMenuElement*>* children =
        [NSMutableArray arrayWithObjects:cutAction, copyAction, pasteAction, selectAllAction, nil];

    // Include Writing Tools and other Apple-suggested actions:
	[children addObjectsFromArray:suggestedActions];
	// If suggestedActions are not included, use this instead to avoid an unused-parameter warning:
	// (void) suggestedActions;

    return [UIMenu menuWithTitle:@"" children:children];
}

@end

static JuceEditMenuDelegate* getJuceEditMenuDelegate()
{
    static JuceEditMenuDelegate* delegate = [JuceEditMenuDelegate new];
    return delegate;
}

#endif // __IPHONE_OS_VERSION_MAX_ALLOWED >= 160000

//==============================================================================
// iOS native edit menu show/hide

void hideIOSMenuNative()
{
    #if __IPHONE_OS_VERSION_MAX_ALLOWED >= 160000
    if (@available(iOS 16.0, *))
    {
        gCurrentMenuEditor = nullptr;

        if (gCurrentEditMenuInteraction != nil)
        {
            [gCurrentEditMenuInteraction dismissMenu];
            gCurrentEditMenuInteraction = nil;
        }

        return;
    }
    #endif

    #pragma clang diagnostic push
    #pragma clang diagnostic ignored "-Wdeprecated-declarations"  // legacy method
    [[UIMenuController sharedMenuController] hideMenu];
    #pragma clang diagnostic pop
}

void showIOSMenuNative (juce::Component& component)
{
    if (auto* peer = component.getPeer())
    {
        if (auto* view = (UIView*) peer->getNativeHandle())
        {
            CGRect targetRect = view.bounds;
			
			if (auto* textEditor = dynamic_cast<juce::TextEditor*> (&component))
			{
				const auto editorBounds = peer->getAreaCoveredBy (*textEditor);
			
				targetRect = CGRectMake (
					static_cast<CGFloat> (editorBounds.getX()),
					static_cast<CGFloat> (editorBounds.getY() + 15),  // (+ x) Offset
					static_cast<CGFloat> (editorBounds.getWidth()),
					static_cast<CGFloat> (editorBounds.getHeight()));
			}
            #if __IPHONE_OS_VERSION_MAX_ALLOWED >= 160000
            if (@available(iOS 16.0, *))
            {
                // Track which JUCE editor should receive cut/copy/paste
                if (auto* textEditor = dynamic_cast<juce::TextEditor*> (&component))
				{
					gCurrentMenuEditor = juce::Component::SafePointer<juce::TextEditor> (textEditor);
				}
				else { gCurrentMenuEditor = {}; }

                UIEditMenuInteraction* editInteraction = nil;

                for (UIInteraction* interaction in view.interactions) {
                    if ([interaction isKindOfClass:[UIEditMenuInteraction class]]) {
                        editInteraction = (UIEditMenuInteraction*) interaction;
                        break;
                    }
                }
                if (editInteraction == nil) {
                    editInteraction = [[UIEditMenuInteraction alloc] initWithDelegate:getJuceEditMenuDelegate()];
                    [view addInteraction:editInteraction];
                }
                gCurrentEditMenuInteraction = editInteraction;
                
                UIEditMenuConfiguration* config =
                    [UIEditMenuConfiguration configurationWithIdentifier:nil
                                                             sourcePoint:CGPointMake (CGRectGetMidX (targetRect),
                                                                                      CGRectGetMinY (targetRect))];
                [editInteraction presentEditMenuWithConfiguration:config];
            }
            else
            #endif
            {
                #pragma clang diagnostic push
                #pragma clang diagnostic ignored "-Wdeprecated-declarations"  // legacy method
                if (dynamic_cast<juce::TextEditor*> (&component) != nullptr)
                {
                    [[UIMenuController sharedMenuController] showMenuFromView:view rect:targetRect];
                }
                else {   // Fallback: centered, if no TextEditor
                    CGRect fallbackRect = CGRectMake (0, 0, view.bounds.size.width, view.bounds.size.height);
                    [[UIMenuController sharedMenuController] showMenuFromView:view rect:fallbackRect];
                }
                #pragma clang diagnostic pop
            }
        }
    }
}
