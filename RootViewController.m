#import "RootViewController.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

#define FREQ_START 17500.0
#define FREQ_ZERO  18000.0
#define FREQ_ONE   19000.0
#define FREQ_END   20000.0
#define SAMPLE_RATE 44100.0
#define BAUD_RATE 100
#define SAMPLES_PER_BIT (SAMPLE_RATE / BAUD_RATE)

@interface RootViewController () <UITextFieldDelegate>
@property (nonatomic, strong) AVAudioEngine *engine;
@property (nonatomic, strong) AVAudioPlayerNode *player;
@property (nonatomic, strong) UITextField *inputField;
@property (nonatomic, strong) UIButton *transmitButton;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIView *progressBar;
@end

@implementation RootViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.1 green:0.1 blue:0.12 alpha:1.0];
    [self setupAudioSystem];
    [self setupInterface];
}

- (void)setupInterface {
    CGFloat w = self.view.bounds.size.width;
    CGFloat safeY = 100;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(0, safeY, w, 40)];
    title.text = @"SonicChat";
    title.font = [UIFont systemFontOfSize:32 weight:UIFontWeightBold];
    title.textColor = [UIColor whiteColor];
    title.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:title];

    self.inputField = [[UITextField alloc] initWithFrame:CGRectMake(30, safeY+80, w-60, 50)];
    self.inputField.backgroundColor = [UIColor colorWithWhite:0.2 alpha:1.0];
    self.inputField.textColor = [UIColor whiteColor];
    self.inputField.font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
    self.inputField.placeholder = @"ENTER MESSAGE...";
    
    NSAttributedString *ph = [[NSAttributedString alloc] initWithString:@"ENTER MESSAGE..."
                                                             attributes:@{NSForegroundColorAttributeName: [UIColor lightGrayColor]}];
    self.inputField.attributedPlaceholder = ph;
    
    self.inputField.textAlignment = NSTextAlignmentCenter;
    self.inputField.layer.cornerRadius = 12;
    self.inputField.returnKeyType = UIReturnKeyDone;
    self.inputField.delegate = self;
    [self.view addSubview:self.inputField];

    self.transmitButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.transmitButton.frame = CGRectMake(30, safeY+150, w-60, 50);
    [self.transmitButton setTitle:@"TRANSMIT" forState:UIControlStateNormal];
    self.transmitButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    self.transmitButton.backgroundColor = [UIColor systemBlueColor];
    [self.transmitButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.transmitButton.layer.cornerRadius = 12;
    [self.transmitButton addTarget:self action:@selector(transmit) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.transmitButton];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, safeY+220, w, 20)];
    self.statusLabel.text = @"READY";
    self.statusLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    self.statusLabel.textColor = [UIColor grayColor];
    self.statusLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:self.statusLabel];
    
    self.progressBar = [[UIView alloc] initWithFrame:CGRectMake(30, safeY+200, 0, 2)];
    self.progressBar.backgroundColor = [UIColor systemBlueColor];
    [self.view addSubview:self.progressBar];
}

- (void)setupAudioSystem {
    self.engine = [[AVAudioEngine alloc] init];
    self.player = [[AVAudioPlayerNode alloc] init];
    [self.engine attachNode:self.player];
    
    AVAudioFormat *fmt = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:SAMPLE_RATE channels:1];
    [self.engine connect:self.player to:self.engine.mainMixerNode format:fmt];
    
    AVAudioSession *sess = [AVAudioSession sharedInstance];
    [sess setCategory:AVAudioSessionCategoryPlayback withOptions:AVAudioSessionCategoryOptionDuckOthers error:nil];
    [sess setActive:YES error:nil];
    
    [self.engine startAndReturnError:nil];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)generateTone:(double)freq samples:(float *)samples offset:(NSUInteger *)offset count:(NSUInteger)count phase:(double *)phase {
    double inc = 2.0 * M_PI * freq / SAMPLE_RATE;
    for (NSUInteger i = 0; i < count; i++) {
        samples[*offset] = sin(*phase) * 1.0f;
        *phase += inc;
        (*offset)++;
        if (*phase > 2.0 * M_PI) *phase -= 2.0 * M_PI;
    }
}

- (void)transmit {
    [self.inputField resignFirstResponder];
    NSString *rawText = self.inputField.text;
    if (rawText.length == 0) return;
    
    NSString *payload = [@" " stringByAppendingString:rawText];
    NSData *data = [payload dataUsingEncoding:NSUTF8StringEncoding];
    
    self.statusLabel.text = @"ENCODING...";
    
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        NSUInteger totalSamples = (data.length * 8 + 2) * SAMPLES_PER_BIT;
        AVAudioFormat *fmt = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:SAMPLE_RATE channels:1];
        AVAudioPCMBuffer *buf = [[AVAudioPCMBuffer alloc] initWithPCMFormat:fmt frameCapacity:(AVAudioFrameCount)totalSamples];
        buf.frameLength = (AVAudioFrameCount)totalSamples;
        
        float *samples = buf.floatChannelData[0];
        NSUInteger idx = 0;
        double phase = 0.0;
        
        [self generateTone:FREQ_START samples:samples offset:&idx count:SAMPLES_PER_BIT phase:&phase];
        
        const uint8_t *bytes = data.bytes;
        for (NSUInteger i = 0; i < data.length; i++) {
            for (int bit = 7; bit >= 0; bit--) {
                double f = (bytes[i] & (1 << bit)) ? FREQ_ONE : FREQ_ZERO;
                [self generateTone:f samples:samples offset:&idx count:SAMPLES_PER_BIT phase:&phase];
            }
        }
        
        [self generateTone:FREQ_END samples:samples offset:&idx count:SAMPLES_PER_BIT phase:&phase];
        
        dispatch_async(dispatch_get_main_queue(), ^{
            self.statusLabel.text = @"TRANSMITTING...";
            self.transmitButton.enabled = NO;
            self.transmitButton.alpha = 0.5;
            
            [UIView animateWithDuration:(double)totalSamples/SAMPLE_RATE delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
                self.progressBar.frame = CGRectMake(30, self.progressBar.frame.origin.y, self.view.bounds.size.width-60, 2);
            } completion:nil];
        });

        self.player.volume = 1.0;
        [self.player scheduleBuffer:buf completionHandler:^{
            dispatch_async(dispatch_get_main_queue(), ^{
                self.statusLabel.text = @"SENT";
                self.transmitButton.enabled = YES;
                self.transmitButton.alpha = 1.0;
                self.inputField.text = @"";
                self.progressBar.frame = CGRectMake(30, self.progressBar.frame.origin.y, 0, 2);
            });
        }];
        
        if (!self.engine.isRunning) [self.engine startAndReturnError:nil];
        [self.player play];
    });
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

@end
